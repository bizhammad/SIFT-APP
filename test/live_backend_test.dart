// End-to-end check of the app's API client and offline library against a
// running SIFT backend. Skipped unless SIFT_LIVE_WORKER_LOG is set:
//
//   SIFT_LIVE_WORKER_LOG=C:/Projects/sift-backend/.local/worker.log \
//     flutter test test/live_backend_test.dart --dart-define=SIFT_API_URL=https://...
//
// The worker log is where a development server prints sign-up codes.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift/api/backend.dart';
import 'package:sift/api/http_sift_api.dart';
import 'package:sift/api/local_store.dart';
import 'package:sift/api/models.dart';
import 'package:sift/services/connectivity_service.dart';
import 'package:sift/services/library_repository.dart';

/// Tokens in memory (no keychain plugin in tests).
class _MemoryTokens extends TokenStore {
  _MemoryTokens() : super(const FlutterSecureStorage());
  String? _a;
  String? _r;
  @override
  Future<String?> access() async => _a;
  @override
  Future<String?> refresh() async => _r;
  @override
  Future<void> save(String access, String refresh) async {
    _a = access;
    _r = refresh;
  }

  @override
  Future<void> clear() async => _a = _r = null;
}

Future<String> _codeFromLog(String path, String purpose, String email, int after) async {
  for (var i = 0; i < 40; i++) {
    final text = await File(path).readAsString();
    final matches = RegExp('\\[dev\\] $purpose code for ${RegExp.escape(email)}: (\\d{6})')
        .allMatches(text.substring(after.clamp(0, text.length)));
    if (matches.isNotEmpty) return matches.last.group(1)!;
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  throw StateError('no $purpose code for $email in $path');
}

Future<void> _until(bool Function() ok, {int seconds = 30}) async {
  for (var i = 0; i < seconds * 4 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
}

void main() {
  final log = Platform.environment['SIFT_LIVE_WORKER_LOG'];

  test('app <-> live backend: auth, offline library, sync, chat memory', () async {
    final api = HttpSiftApi(tokens: _MemoryTokens());
    Backend.api = api;
    ConnectivityService.probeServer = false;
    ConnectivityService.instance.setForTest(true);
    LocalStore.useDisk = false;
    LibraryRepository.prefetchThumbnails = false;

    final email = 'app-live-${DateTime.now().millisecondsSinceEpoch}@example.com';

    // ── sign up the way the app does: check email, code, verify, register
    expect(await api.isRegistered(email), isFalse);
    final before = await File(log!).length();
    await api.sendCode(email, CodePurpose.register);
    final code = await _codeFromLog(log, 'register', email, before);
    expect(await api.verifyCode(email, '000000' == code ? '111111' : '000000', CodePurpose.register), isFalse);
    expect(await api.verifyCode(email, code, CodePurpose.register), isTrue);
    final me = await api.register(email: email, code: code, password: 'appLive123!', displayName: 'App Live');
    expect(me.email, email);
    expect(me.planId, isNotNull);
    expect(await api.isRegistered(email), isTrue);

    // profile, plan, preferences
    final plan = await api.getMyPlan();
    expect(plan.plan.dailySaves, greaterThan(0));
    final updated = await api.updateMe(preferences: {'onboarded': true, 'notify_summaries': true});
    expect(updated.preferences['onboarded'], isTrue);
    expect((await api.getAvatars()).first.id, isNotEmpty);
    expect((await api.getNotifications()).length, 3);

    // ── library through the repository (what the screens use)
    final repo = LibraryRepository.instance;
    await repo.open(email);
    await repo.ready;
    final cat = await repo.createCategory(
      name: 'Articles',
      description: 'Long reads, blog posts and articles I want to read properly later on.',
      icon: 'book',
    );
    expect(cat.icon, 'book');

    final local = await repo.saveLink('https://example.com/some/article', note: 'from the live test');
    expect(local.isLocal, isTrue);
    await _until(() => repo.items.isNotEmpty && !repo.items.first.isLocal);
    final saved = repo.items.first;
    expect(saved.isLocal, isFalse, reason: 'save reached the server');
    expect(repo.pendingCount, 0);

    // ── offline: changes apply locally and wait in the outbox
    ConnectivityService.instance.setForTest(false);
    await repo.setFavorite(saved.id, true);
    await repo.addNote(saved.id, 'written offline');
    await repo.rename(saved.id, 'Renamed offline');
    final offlineSave = await repo.saveLink('https://example.com/offline/page');
    expect(repo.pendingCount, 4);
    expect(repo.byId(saved.id)!.isFavorite, isTrue);
    expect(repo.byId(saved.id)!.displayTitle, 'Renamed offline');
    expect(repo.searchLocal('written offline').map((i) => i.id), contains(saved.id));
    expect(repo.byId(offlineSave.id), isNotNull);

    // ── back online: the outbox replays and the server agrees
    ConnectivityService.instance.setForTest(true);
    await repo.sync();
    expect(repo.pendingCount, 0);
    final server = await api.getItem(saved.id);
    expect(server.isFavorite, isTrue);
    expect(server.customTitle, 'Renamed offline');
    expect(server.notes.map((n) => n.body), contains('written offline'));
    expect(repo.items.where((i) => i.isLocal), isEmpty, reason: 'offline save got its server id');
    expect(repo.items.length, 2);

    // incremental sync picks up the note's server id
    await repo.sync();
    expect(repo.byId(saved.id)!.notes.where((n) => n.isLocal), isEmpty);

    // move + delete
    await repo.moveTo(saved.id, cat.id);
    await _until(() => repo.pendingCount == 0);
    expect((await api.getItem(saved.id)).categoryId, cat.id);
    expect(repo.categories.firstWhere((c) => c.id == cat.id).itemCount, 1);

    // ── search
    final hits = await api.search('article');
    expect(hits, isNotEmpty);

    // ── chat with memory
    final first = await api.chat('Remember that I love Japanese food');
    expect(first.reply.actions.map((a) => a.type), contains('memory_saved'));
    final again = await api.chat('What did I just ask?', conversationId: first.conversationId);
    expect(again.reply.content, contains('Japanese'));
    expect((await api.getMemories()).first.content, contains('Japanese'));
    final convs = await api.getConversations();
    expect(convs.first.id, first.conversationId);
    expect((await api.getConversation(first.conversationId)).length, 4);

    // ── token refresh: a bad access token is replaced transparently
    final tokens = api.tokens;
    await tokens.save('not-a-valid-token', (await tokens.refresh())!);
    expect((await api.getMe()).email, email);

    // ── clean up
    await repo.delete(offlineSave.id.startsWith(localIdPrefix) ? repo.items.last.id : offlineSave.id);
    await repo.close(wipe: true);
    await api.deleteMe();
  }, skip: log == null ? 'set SIFT_LIVE_WORKER_LOG to run against a live backend' : false,
      timeout: const Timeout(Duration(minutes: 3)));
}
