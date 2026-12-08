import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/networking/api_client.dart';
import '../../core/providers.dart';

/// An in-app order update. The server creates at most one per status change (deduplicated by key).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.orderId,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Json j) => AppNotification(
    id: j['id'] as String,
    orderId: j['orderId'] as String?,
    title: j['title'] as String,
    body: j['body'] as String,
    read: j['readAt'] != null,
    createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
  );

  final String id;
  final String? orderId;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;
}

class NotificationsRepository {
  const NotificationsRepository(this._api);

  final ApiClient _api;

  Future<List<AppNotification>> list() async => (await _api.get(
    '/notifications',
    query: {'pageSize': 30},
  )).list.map(AppNotification.fromJson).toList();

  Future<void> markAllRead() => _api.post('/notifications/read-all');
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(apiClientProvider)),
);

final notificationsProvider = FutureProvider.autoDispose<List<AppNotification>>(
  (ref) => ref.watch(notificationsRepositoryProvider).list(),
);
