import 'dart:async';

import '../api/local_store.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'connectivity_service.dart';
import 'library_repository.dart';
import 'library_service.dart';
import 'memory_service.dart';
import 'notification_service.dart';
import 'preferences_service.dart';
import 'share_intake.dart';

/// Starts and stops everything that belongs to the signed-in user.
class Session {
  Session._();

  static String? _active;
  static Future<void>? _starting;

  /// Opens the signed-in user's data (safe to call more than once).
  static Future<void> start() {
    final email = AuthService.instance.currentUser?.email;
    if (email == null) return Future.value();
    ConnectivityService.instance.start();
    if (_active == email && _starting != null) return _starting!;
    _active = email;
    return _starting = () async {
      await LibraryRepository.instance.open(email);
      await Future.wait([
        LibraryService.instance.load(email),
        PreferencesService.instance.load(email),
      ]);
      unawaited(NotificationService.instance.load(email));
      unawaited(ChatService.instance.load(email));
      unawaited(MemoryService.instance.load(email));
      ShareIntake.instance.flush();
      // links shared while signed out (or before the app was opened)
      unawaited(ShareIntake.instance.drain());
    }();
  }

  /// Closes the user's data. With [wipe] (sign out, account deleted) their
  /// offline copy is removed from this device.
  static Future<void> end({bool wipe = true}) async {
    final email = _active;
    _active = null;
    _starting = null;
    NotificationService.instance.unload();
    ChatService.instance.unload();
    MemoryService.instance.unload();
    PreferencesService.instance.unload();
    LibraryService.instance.unload();
    await LibraryRepository.instance.close(wipe: wipe);
    if (wipe && email != null) {
      await LocalStore.instance.removePrefix('u_${email.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}_');
    }
  }
}
