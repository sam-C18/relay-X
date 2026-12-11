import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../contracts/network_status_monitor.dart';
import '../persistence/sqlite_sos_storage.dart';

/// Delivers the durable SOS outbox whenever a network is available.
/// HTTP remains the source of truth for reachability; link state alone is not
/// treated as proof that the backend can be reached.
class BackendSyncWorker {
  BackendSyncWorker({
    required this.storage,
    required this.network,
    required this.apiBaseUrl,
    http.Client? client,
    DateTime Function()? now,
  })  : _client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  final SqliteSosStorage storage;
  final NetworkStatusMonitor network;
  final String apiBaseUrl;
  final http.Client _client;
  final DateTime Function() _now;
  StreamSubscription<NetworkStatus>? _networkSubscription;
  Timer? _retryTimer;
  bool _running = false;
  bool _disposed = false;

  bool get isConfigured {
    final uri = Uri.tryParse(apiBaseUrl.trim());
    return uri != null && uri.scheme == 'https' && uri.hasAuthority;
  }

  Future<void> start() async {
    if (!isConfigured || _disposed) return;
    _networkSubscription ??= network.changes.listen((_) => flush());
    _retryTimer ??= Timer.periodic(const Duration(seconds: 15), (_) => flush());
    await flush();
  }

  Future<void> flush() async {
    if (!isConfigured || _disposed || _running) return;
    _running = true;
    try {
      final items = await storage.outbox.getPending(now: _now().toUtc());
      for (final item in items) {
        if (_disposed) break;
        final message = item.message;
        if (!message.expiresAt.isAfter(_now().toUtc())) {
          await storage.expireBackendSync(message.messageId);
          continue;
        }
        try {
          final response = await _client
              .post(
                Uri.parse('${apiBaseUrl.replaceFirst(RegExp(r'/+$'), '')}/sos'),
                headers: const {'Content-Type': 'application/json'},
                body: jsonEncode(message.toJson()),
              )
              .timeout(const Duration(seconds: 12));
          if (response.statusCode == 200 || response.statusCode == 201) {
            final body = jsonDecode(response.body) as Map<String, dynamic>;
            if (body['messageId'] == message.messageId &&
                body['duplicate'] is bool) {
              await storage.acknowledgeBackendSync(
                message.messageId,
                duplicate: body['duplicate'] as bool,
              );
              continue;
            }
          }
          await _scheduleRetry(message.messageId, item.attemptCount,
              'http_${response.statusCode}');
        } catch (_) {
          await _scheduleRetry(message.messageId, item.attemptCount, 'network');
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<void> _scheduleRetry(
      String messageId, int attemptCount, String errorCode) async {
    final exponent = attemptCount.clamp(0, 10);
    final seconds = (1 << exponent).clamp(5, 3600).toInt();
    await storage.outbox.recordRetry(
      messageId,
      nextAttemptAt: _now().toUtc().add(Duration(seconds: seconds)),
      errorCode: errorCode,
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _retryTimer?.cancel();
    await _networkSubscription?.cancel();
    _client.close();
  }
}
