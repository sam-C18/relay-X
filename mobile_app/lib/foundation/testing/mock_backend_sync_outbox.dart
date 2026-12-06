import 'dart:async';

import '../contracts/sos_protocol.dart';
import '../persistence/sqlite_sos_storage.dart';

/// In-memory backend outbox fake for UI and application tests.
class MockBackendSyncOutbox implements BackendSyncOutbox, BackendSyncQueue {
  MockBackendSyncOutbox([Iterable<BackendSyncOutboxItem> items = const []])
      : items = List.of(items);

  final List<BackendSyncOutboxItem> items;
  final Map<String, Completer<void>> _acceptanceWaiters = {};

  void add(BackendSyncOutboxItem item) {
    items.add(item);
    _acceptanceWaiters.remove(item.message.messageId)?.complete();
  }

  Future<void> waitForMessageId(String messageId) {
    if (items.any((item) => item.message.messageId == messageId)) {
      return Future<void>.value();
    }
    return _acceptanceWaiters
        .putIfAbsent(messageId, Completer<void>.new)
        .future
        .timeout(const Duration(seconds: 2));
  }

  @override
  Future<BackendSyncEnqueueResult> enqueue(SosEnvelope message) async {
    if (items.any((item) => item.message.messageId == message.messageId)) {
      return BackendSyncEnqueueResult.duplicate;
    }
    add(BackendSyncOutboxItem(
      message: message,
      attemptCount: 0,
      nextAttemptAt: null,
      lastErrorCode: null,
      enqueuedAt: DateTime.now().toUtc(),
    ));
    return BackendSyncEnqueueResult.queued;
  }

  @override
  Future<List<BackendSyncOutboxItem>> getAll({int limit = 100}) async {
    if (limit <= 0) throw ArgumentError.value(limit, 'limit');
    return List.unmodifiable(items.take(limit));
  }

  @override
  Future<List<BackendSyncOutboxItem>> getPending({
    DateTime? now,
    int limit = 50,
  }) async {
    if (limit <= 0) throw ArgumentError.value(limit, 'limit');
    final current = now ?? DateTime.now();
    return List.unmodifiable(items.where((item) {
      final retryAt = item.nextAttemptAt;
      return retryAt == null || !retryAt.isAfter(current);
    }).take(limit));
  }

  @override
  Future<bool> recordRetry(
    String messageId, {
    required DateTime nextAttemptAt,
    String? errorCode,
  }) async {
    final index =
        items.indexWhere((item) => item.message.messageId == messageId);
    if (index < 0) return false;
    final item = items[index];
    items[index] = BackendSyncOutboxItem(
      message: item.message,
      attemptCount: item.attemptCount + 1,
      nextAttemptAt: nextAttemptAt,
      lastErrorCode: errorCode,
      enqueuedAt: item.enqueuedAt,
    );
    return true;
  }
}
