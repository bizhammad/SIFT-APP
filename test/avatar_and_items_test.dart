import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sift/api/models.dart';
import 'package:sift/api/sift_api.dart';
import 'package:sift/screens/profile/plan_screen.dart';
import 'package:sift/state/providers.dart';
import 'package:sift/theme/sift_theme.dart';
import 'package:sift/widgets/avatar/avatar_picker_sheet.dart';
import 'package:sift/widgets/items/item_card.dart';

const _avatars = [
  AvatarOption(id: 'fox', name: 'Fox', inPlan: true, unlocked: true, position: 0),
  AvatarOption(id: 'owl', name: 'Owl', inPlan: true, unlocked: true, position: 1),
  AvatarOption(
      id: 'koala', name: 'Koala', inPlan: true, unlocked: false, hint: 'Save 50 items', position: 2),
  // locked AND not in plan: the plan wins
  AvatarOption(
      id: 'tiger', name: 'Tiger', inPlan: false, unlocked: false, hint: 'Save 150 items', position: 3),
];

/// Serves fixed data and records PATCH /me calls.
class _StubApi implements SiftApi {
  _StubApi({this.patchError});

  final ApiException? patchError;
  final patched = <String>[];
  var me = const Me(id: '1', email: 'ali@example.com', displayName: 'Ali', avatarId: 'fox');

  @override
  Future<Me> getMe() async => me;

  @override
  Future<List<AvatarOption>> getAvatars() async => _avatars;

  @override
  Future<Me> updateMe({String? displayName, String? avatarId, Map<String, dynamic>? preferences}) async {
    patched.add(avatarId!);
    if (patchError != null) throw patchError!;
    return me = me.copyWith(avatarId: avatarId);
  }

  @override
  Future<List<Plan>> getPlans() async => const [];

  @override
  Future<MyPlan> getMyPlan() async => const MyPlan(
        plan: Plan(
          id: 'free',
          name: 'Free',
          priceLabel: 'Free',
          dailySaves: 30,
          dailyChats: 50,
          maxCategories: 10,
          notesPerItem: 3,
        ),
        savesToday: 0,
        chatsToday: 0,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder _inTile(String id, Finder matching) =>
    find.descendant(of: find.byKey(ValueKey('avatar-$id')), matching: matching);

Future<void> _pumpSheet(WidgetTester tester, _StubApi api) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [apiProvider.overrideWithValue(api)],
    retry: (_, _) => null,
    child: MaterialApp(
      theme: buildSiftTheme(),
      home: const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: AvatarPickerSheet())),
    ),
  ));
  // provider futures, then a few animation frames (the selected avatar loops forever)
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('avatar picker states', () {
    test('tile state: selected > not in plan > locked > unlocked', () {
      expect(AvatarTileState.of(_avatars[0], 'fox'), AvatarTileState.selected);
      expect(AvatarTileState.of(_avatars[1], 'fox'), AvatarTileState.unlocked);
      expect(AvatarTileState.of(_avatars[2], 'fox'), AvatarTileState.locked);
      expect(AvatarTileState.of(_avatars[3], 'fox'), AvatarTileState.notInPlan);
    });

    testWidgets('shows check, lock + hint, and Pro tag', (tester) async {
      await _pumpSheet(tester, _StubApi());

      // selected: ring + check
      expect(_inTile('fox', find.byKey(const ValueKey('avatar-check'))), findsOneWidget);
      // unlocked: plain
      expect(_inTile('owl', find.byKey(const ValueKey('avatar-check'))), findsNothing);
      expect(_inTile('owl', find.byKey(const ValueKey('avatar-lock'))), findsNothing);
      // locked by progress: lock + hint text
      expect(_inTile('koala', find.byKey(const ValueKey('avatar-lock'))), findsOneWidget);
      expect(_inTile('koala', find.text('Save 50 items')), findsOneWidget);
      // not in plan (and locked): Pro tag, no lock
      expect(_inTile('tiger', find.byKey(const ValueKey('avatar-pro'))), findsOneWidget);
      expect(_inTile('tiger', find.byKey(const ValueKey('avatar-lock'))), findsNothing);
    });

    testWidgets('tapping an unlocked avatar selects it', (tester) async {
      final api = _StubApi();
      await _pumpSheet(tester, api);

      await tester.tap(find.byKey(const ValueKey('avatar-owl')));
      await tester.pump();
      // optimistic: selected before the request finishes
      expect(_inTile('owl', find.byKey(const ValueKey('avatar-check'))), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.patched, ['owl']);
      expect(_inTile('fox', find.byKey(const ValueKey('avatar-check'))), findsNothing);
    });

    testWidgets('a locked avatar shows its hint without calling the API', (tester) async {
      final api = _StubApi();
      await _pumpSheet(tester, api);

      await tester.tap(find.byKey(const ValueKey('avatar-koala')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Koala is locked. Save 50 items to unlock it.'), findsOneWidget);
      expect(api.patched, isEmpty);
      await tester.pump(const Duration(seconds: 4)); // toast hides
      expect(find.byKey(const ValueKey('avatar-toast')), findsNothing);
    });

    testWidgets('a server rejection rolls back and shows the message', (tester) async {
      final api = _StubApi(
        patchError: const ApiException(403, 'avatar_locked', 'Locked. Save 50 items to unlock it.'),
      );
      await _pumpSheet(tester, api);

      await tester.tap(find.byKey(const ValueKey('avatar-owl')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(api.patched, ['owl']);
      expect(_inTile('fox', find.byKey(const ValueKey('avatar-check'))), findsOneWidget);
      expect(_inTile('owl', find.byKey(const ValueKey('avatar-check'))), findsNothing);
      expect(find.text('Locked. Save 50 items to unlock it.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a Pro avatar opens the Plan screen', (tester) async {
      final api = _StubApi();
      await _pumpSheet(tester, api);

      await tester.tap(find.byKey(const ValueKey('avatar-tiger')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(PlanScreen), findsOneWidget);
      expect(api.patched, isEmpty);
    });
  });

  group('ItemCard', () {
    SiftItem item({String? thumb, ItemStatus status = ItemStatus.ready, bool fav = false}) => SiftItem(
          id: 'x',
          url: 'https://www.instagram.com/reel/x/',
          platform: SiftPlatform.instagram,
          mediaType: 'reel',
          status: status,
          title: 'Creamy garlic pasta',
          author: '@dinnerwithmia',
          thumbnailUrl: thumb,
          isFavorite: fav,
          createdAt: DateTime(2026, 11, 1),
        );

    Future<void> pumpCard(WidgetTester tester, SiftItem i, {String? category}) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildSiftTheme(),
        home: Scaffold(
          body: Center(child: SizedBox(width: 180, child: ItemCard(item: i, categoryName: category))),
        ),
      ));
      await tester.pump();
    }

    testWidgets('without a thumbnail: platform placeholder + badge', (tester) async {
      await pumpCard(tester, item(status: ItemStatus.bookmark, fav: true), category: 'Recipes');

      expect(find.byType(CachedNetworkImage), findsNothing);
      expect(find.byKey(const ValueKey('thumb-placeholder')), findsOneWidget);
      expect(find.byType(PlatformBadge), findsOneWidget);
      expect(find.byKey(const ValueKey('status-bookmark')), findsOneWidget);
      expect(find.text('Creamy garlic pasta'), findsOneWidget);
      expect(find.text('@dinnerwithmia'), findsOneWidget);
      expect(find.text('Recipes'), findsOneWidget);
      expect(find.byKey(const ValueKey('fav-star')), findsOneWidget);
    });

    testWidgets('with a thumbnail: cached image, portrait for reels', (tester) async {
      const url = 'https://example.com/thumb.jpg';
      await pumpCard(tester, item(thumb: url, status: ItemStatus.processing));

      final image = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
      expect(image.imageUrl, url);
      final ratio = tester.widget<AspectRatio>(
        find.descendant(of: find.byType(ItemCard), matching: find.byType(AspectRatio)),
      );
      expect(ratio.aspectRatio, 9 / 16);
      expect(find.byKey(const ValueKey('status-processing')), findsOneWidget);
      expect(find.text('Processing'), findsOneWidget);
      expect(find.byKey(const ValueKey('fav-star')), findsNothing);
    });

    testWidgets('ready items have no status badge; YouTube is 16:9', (tester) async {
      await pumpCard(
        tester,
        SiftItem(
          id: 'y',
          url: 'https://youtube.com/watch?v=y',
          platform: SiftPlatform.youtube,
          mediaType: 'video',
          status: ItemStatus.ready,
          title: 'Video',
          createdAt: DateTime(2026),
        ),
      );
      expect(find.byType(StatusBadge), findsNothing);
      final ratio = tester.widget<AspectRatio>(
        find.descendant(of: find.byType(ItemCard), matching: find.byType(AspectRatio)),
      );
      expect(ratio.aspectRatio, 16 / 9);
    });
  });
}
