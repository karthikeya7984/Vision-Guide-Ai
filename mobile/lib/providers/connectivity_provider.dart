import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../core/utils/app_log.dart';

/// Reports whether the phone has an internet connection. Offline is a normal
/// state, not an error: only the cloud features are affected.
class ConnectivityProvider extends ChangeNotifier {
  ConnectivityProvider({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  List<ConnectivityResult> _results = const [ConnectivityResult.none];

  bool get isOnline => _results.any((result) => result != ConnectivityResult.none);
  List<ConnectivityResult> get results => _results;

  String get label {
    if (!isOnline) return 'Offline';
    if (_results.contains(ConnectivityResult.wifi)) return 'Online, Wi-Fi';
    if (_results.contains(ConnectivityResult.mobile)) return 'Online, mobile data';
    if (_results.contains(ConnectivityResult.ethernet)) return 'Online, Ethernet';
    return 'Online';
  }

  Future<void> initialize() async {
    try {
      _results = await _connectivity.checkConnectivity();
      _subscription = _connectivity.onConnectivityChanged.listen((results) {
        _results = results;
        notifyListeners();
      });
      notifyListeners();
    } catch (error) {
      AppLog.warn('Connectivity could not be read', error: error);
      _results = const [ConnectivityResult.none];
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
