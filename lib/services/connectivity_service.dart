import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';

import '../api/http_sift_api.dart';

/// Whether the SIFT server can be reached right now.
///
/// The device's network state alone isn't enough (Wi-Fi without internet,
/// the laptop running the server asleep, the tunnel down), so whenever the
/// network changes or a request fails, it pings the server's /health.
/// While offline it re-checks every 15 seconds and on app resume.
class ConnectivityService extends ChangeNotifier with WidgetsBindingObserver {
  ConnectivityService._();
  static final instance = ConnectivityService._();

  bool _online = true;
  bool get online => _online;
  bool get offline => !_online;

  /// True once the first check has finished.
  bool checked = false;

  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _retry;
  bool _started = false;
  Future<bool>? _probing;

  final _dio = Dio(BaseOptions(
    baseUrl: kApiBaseUrl,
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
  ));

  /// Fires with `true` each time the server becomes reachable again.
  final _reconnected = StreamController<void>.broadcast();
  Stream<void> get reconnected => _reconnected.stream;

  /// Tests turn this off: no real network, no plugin; state comes from [setForTest].
  static bool probeServer = true;

  void start() {
    if (_started || !probeServer) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    try {
      _sub = Connectivity().onConnectivityChanged.listen(
        (r) {
          if (r.every((c) => c == ConnectivityResult.none)) {
            _set(false);
          } else {
            check();
          }
        },
        onError: (Object _) {}, // plugin missing: rely on /health and request results
      );
    } catch (_) {
      // plugin missing: rely on /health and request results
    }
    check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  /// Pings the server. Concurrent calls share one request.
  Future<bool> check() {
    if (!probeServer) return Future.value(_online);
    return _probe();
  }

  Future<bool> _probe() => _probing ??= () async {
        try {
          final res = await _dio.get<dynamic>('/health');
          final ok = res.statusCode == 200;
          _set(ok);
          return ok;
        } catch (_) {
          _set(false);
          return false;
        } finally {
          checked = true;
          _probing = null;
        }
      }();

  /// A request reached the server.
  void reportOnline() => _set(true);

  /// A request couldn't reach the server.
  void reportOffline() => _set(false);

  void _set(bool value) {
    _retry?.cancel();
    if (!value) _retry = Timer(const Duration(seconds: 15), check);
    if (value == _online) return;
    _online = value;
    notifyListeners();
    if (value) _reconnected.add(null);
  }

  @visibleForTesting
  void setForTest(bool value) {
    checked = true;
    _set(value);
    _retry?.cancel();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
