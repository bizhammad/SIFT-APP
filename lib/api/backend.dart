import 'http_sift_api.dart';
import 'sift_api.dart';

/// The one [SiftApi] the whole app uses. Singleton services (auth, library,
/// chat, notifications) read it from here; Riverpod's `apiProvider` returns it
/// too. Tests swap it for a FakeSiftApi.
class Backend {
  Backend._();

  static SiftApi api = HttpSiftApi();

  /// Set by the app shell: called when the server rejects the session
  /// (password changed elsewhere, account removed, refresh token expired).
  static void Function()? onSessionExpired;

  static void wireSessionExpiry() {
    final a = api;
    if (a is HttpSiftApi) a.onSessionExpired = () => onSessionExpired?.call();
  }
}
