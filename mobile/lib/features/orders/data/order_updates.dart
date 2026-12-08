import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/config/app_config.dart';
import '../../../core/storage/token_store.dart';

class OrderStatusPush {
  const OrderStatusPush({required this.orderId, required this.status});

  final String orderId;
  final String status;
}

/// Real-time order updates over Socket.IO. The tracking screen also polls the order on a timer,
/// so it stays correct when the socket cannot connect (proxy, flaky network, expired token).
class OrderUpdates {
  OrderUpdates(this._tokens);

  final TokenStore _tokens;
  io.Socket? _socket;
  final _controller = StreamController<OrderStatusPush>.broadcast();

  Stream<OrderStatusPush> get stream => _controller.stream;

  bool _disposed = false;

  /// Whether a socket is open (or opening). For tests.
  @visibleForTesting
  bool get hasSocket => _socket != null;

  Future<void> connect() async {
    if (_socket != null || _disposed) return;
    final tokens = await _tokens.read();
    // The screen may have closed while the token was being read: never open an orphaned socket.
    if (tokens == null || _disposed || _socket != null) return;
    final socket = io.io(
      AppConfig.apiBaseUrl,
      io.OptionBuilder()
          .setPath('/realtime')
          .setTransports(['websocket'])
          .setAuth({'token': tokens.accessToken})
          .disableAutoConnect()
          .build(),
    );
    socket.on('order:status', (dynamic data) {
      if (data is Map && !_controller.isClosed) {
        _controller.add(
          OrderStatusPush(
            orderId: '${data['orderId']}',
            status: '${data['status']}',
          ),
        );
      }
    });
    socket.connect();
    _socket = socket;
  }

  void dispose() {
    _disposed = true;
    _socket?.dispose();
    _socket = null;
    unawaited(_controller.close());
  }
}
