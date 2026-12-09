import 'package:flutter/material.dart';

import '../foundation/persistence/sqlite_sos_storage.dart';
import '../widgets/app_theme.dart';

class IncomingSosFeedScreen extends StatefulWidget {
  const IncomingSosFeedScreen({
    super.key,
    required this.outbox,
    required this.localOriginId,
  });

  final BackendSyncOutbox? outbox;
  final String? localOriginId;

  @override
  State<IncomingSosFeedScreen> createState() => _IncomingSosFeedScreenState();
}

class _IncomingSosFeedScreenState extends State<IncomingSosFeedScreen> {
  late Future<List<BackendSyncOutboxItem>> _alertsFuture;

  @override
  void initState() {
    super.initState();
    _alertsFuture = _loadAlerts();
  }

  Future<List<BackendSyncOutboxItem>> _loadAlerts() async {
    final outbox = widget.outbox;
    final localOriginId = widget.localOriginId;
    if (outbox == null || localOriginId == null) return const [];

    final now = DateTime.now().toUtc();
    final seenIds = <String>{};
    final alerts = <BackendSyncOutboxItem>[];
    for (final item in await outbox.getAll()) {
      final message = item.message;
      if (message.originId == localOriginId ||
          !message.expiresAt.isAfter(now) ||
          !seenIds.add(message.messageId)) {
        continue;
      }
      alerts.add(item);
    }
    alerts.sort((left, right) =>
        right.message.createdAt.compareTo(left.message.createdAt));
    return alerts;
  }

  Future<void> _refresh() async {
    setState(() => _alertsFuture = _loadAlerts());
    await _alertsFuture;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            _buildForwardingNote(),
            Expanded(
              child: widget.outbox == null
                  ? _buildUnavailable()
                  : FutureBuilder<List<BackendSyncOutboxItem>>(
                      future: _alertsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snapshot.hasError) return _buildError();
                        final alerts = snapshot.data ?? const [];
                        if (alerts.isEmpty) return _buildEmpty();
                        return RefreshIndicator(
                          onRefresh: _refresh,
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                            itemCount: alerts.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) =>
                                _IncomingAlertCard(item: alerts[index]),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'This feed shows unexpired records currently held in the backend-sync outbox. Acknowledged payloads are not retained here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textMuted, fontSize: 10),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Text(
              'INCOMING SOS',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh feed',
            onPressed: widget.outbox == null ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildForwardingNote() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warningOrange.withValues(alpha: 0.08),
        border:
            Border.all(color: AppTheme.warningOrange.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded,
              color: AppTheme.warningOrange, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Multi-hop forwarding is deferred in this build. An alert appearing here does not mean it was forwarded to another peer.',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailable() => const _FeedMessage(
        icon: Icons.storage_rounded,
        title: 'Incoming feed unavailable',
        detail: 'Local SOS storage is unavailable on this platform.',
      );

  Widget _buildError() => const _FeedMessage(
        icon: Icons.error_outline_rounded,
        title: 'Could not load incoming SOS',
        detail: 'Local feed data could not be read. Try refreshing.',
      );

  Widget _buildEmpty() => const _FeedMessage(
        icon: Icons.notifications_none_rounded,
        title: 'No active incoming SOS',
        detail: 'Validated, unexpired incoming alerts will appear here.',
      );
}

class _IncomingAlertCard extends StatelessWidget {
  const _IncomingAlertCard({required this.item});

  final BackendSyncOutboxItem item;

  @override
  Widget build(BuildContext context) {
    final message = item.message;
    final isCancelled = message.status == 'cancelled';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCancelled
                    ? Icons.notifications_off_outlined
                    : Icons.warning_amber_rounded,
                color: isCancelled ? AppTheme.textMuted : AppTheme.sosRed,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isCancelled ? 'Cancelled alert' : 'Active incoming alert',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (message.hopCount > 0)
                Text(
                  '${message.hopCount} prior hops',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 10,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _FeedDetail(label: 'MESSAGE ID', value: message.messageId),
          const SizedBox(height: 8),
          const _FeedDetail(
            label: 'VALIDATION',
            value: 'Accepted by this device',
          ),
          const SizedBox(height: 8),
          _FeedDetail(
            label: 'EXPIRES',
            value: _formatTime(message.expiresAt),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    final date = '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
    final time = '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }
}

class _FeedDetail extends StatelessWidget {
  const _FeedDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      );
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppTheme.textMuted, size: 34),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
}
