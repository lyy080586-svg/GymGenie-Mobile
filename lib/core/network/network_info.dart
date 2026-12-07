/// GymGenie — Network Connectivity Checker
///
/// Provides a simple abstraction over [connectivity_plus] to check
/// whether the device is online. Used by repositories to decide
/// between remote and cached data.
library;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/utils/app_logger.dart';

/// Abstract interface for testability.
abstract class NetworkInfo {
  /// Returns `true` if the device currently has network access.
  Future<bool> get isConnected;
}

/// Concrete implementation backed by [Connectivity].
class NetworkInfoImpl implements NetworkInfo {
  const NetworkInfoImpl(this._connectivity);

  final Connectivity _connectivity;

  @override
  Future<bool> get isConnected async {
    final result = await _connectivity.checkConnectivity();
    final connected = !result.contains(ConnectivityResult.none);
    AppLogger.d('Network connectivity check: $result (connected=$connected)');
    return connected;
  }
}

// ── Riverpod Providers ──────────────────────────────────────────────────

/// Provides the [Connectivity] plugin instance.
final connectivityProvider = Provider<Connectivity>(
  (ref) => Connectivity(),
);

/// Provides [NetworkInfo] for checking internet availability.
final networkInfoProvider = Provider<NetworkInfo>(
  (ref) => NetworkInfoImpl(ref.watch(connectivityProvider)),
);
