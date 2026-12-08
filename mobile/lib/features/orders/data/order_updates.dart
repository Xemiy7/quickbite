import 'dart:async';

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

  Future<void> connect() async {
    if (_socket != null) return;
    final tokens = await _tokens.read();
    if (tokens == null) return;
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
      if (data is Map) {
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
    _socket?.dispose();
    _socket = null;
    unawaited(_controller.close());
  }
}
