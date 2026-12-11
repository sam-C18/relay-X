import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../foundation/application/local_sos_envelope_factory.dart';
import '../models/sos_message.dart';
import '../widgets/app_theme.dart';

class SosSentScreen extends StatefulWidget {
  const SosSentScreen({
    super.key,
    required this.message,
    required this.protocolEnvelope,
    this.onConfirmedSos,
  });

  final SosMessage message;
  final ConfirmedSosMessage protocolEnvelope;
  final Future<void> Function(ConfirmedSosMessage)? onConfirmedSos;

  @override
  State<SosSentScreen> createState() => _SosSentScreenState();
}

class _SosSentScreenState extends State<SosSentScreen> {
  bool _isSending = true;
  bool _wasSent = false;
  bool _usedV1Queue = false;
  Timer? _tipTimer;
  int _tipIndex = 0;

  static const _calmTips = [
    'Breathe slowly: inhale 4 seconds, hold 4, exhale 4.',
    'Drop your shoulders and unclench your jaw.',
    'If safe, move to a visible, sheltered spot and conserve phone battery.',
    'Keep Bluetooth & Nearby on so nearby RELAYX devices can receive your packet.',
    'Sending or queueing does not mean emergency responders have dispatched.',
  ];

  @override
  void initState() {
    super.initState();
    _publish();
    _tipTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted) return;
      setState(() {
        _tipIndex = (_tipIndex + 1) % _calmTips.length;
      });
    });
  }

  @override
  void dispose() {
    _tipTimer?.cancel();
    super.dispose();
  }

  Future<void> _publish() async {
    try {
      final callback = widget.onConfirmedSos;
      if (callback == null) {
        if (mounted) {
          setState(() {
            _isSending = false;
            _wasSent = kIsWeb;
          });
        }
        return;
      }
      await callback(widget.protocolEnvelope);
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _wasSent = true;
        _usedV1Queue = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _wasSent = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  children: [
                    _buildConfirmationMark(),
                    const SizedBox(height: 14),
                    Text(
                      _wasSent ? 'SOS SAVED LOCALLY' : 'SOS NOT CONFIRMED',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _wasSent
                            ? AppTheme.successGreen
                            : AppTheme.warningOrange,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isSending
                          ? 'Preparing local delivery...'
                          : _wasSent
                              ? 'Saved on this device. Nearby peer delivery will be attempted when a peer is connected.'
                              : 'Publish did not complete. Check the queue before retrying.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (_isSending)
                      const CircularProgressIndicator()
                    else
                      _buildDeliveryState(),
                    const SizedBox(height: 16),
                    _buildDisclaimer(),
                    if (_wasSent) ...[
                      const SizedBox(height: 12),
                      _buildCalmTips(),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: Text(_wasSent ? 'PREPARE ANOTHER SOS' : 'RETURN'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
        ),
        child: Row(
          children: [
            Icon(Icons.shield_outlined,
                color: AppTheme.textSecondary, size: 18),
            const SizedBox(width: 10),
            Text(
              'RELAYX SOS STATUS',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );

  Widget _buildConfirmationMark() => Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: (_wasSent ? AppTheme.successGreen : AppTheme.warningOrange)
              .withValues(alpha: 0.12),
          border: Border.all(
            color: (_wasSent ? AppTheme.successGreen : AppTheme.warningOrange)
                .withValues(alpha: 0.38),
          ),
        ),
        child: Icon(
          _wasSent ? Icons.check_rounded : Icons.more_horiz_rounded,
          color: _wasSent ? AppTheme.successGreen : AppTheme.warningOrange,
          size: 38,
        ),
      );

  Widget _buildDeliveryState() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StatusRow(
              label: 'LOCAL STATE',
              value: _wasSent ? 'Saved locally' : 'Local save not confirmed',
            ),
            const SizedBox(height: 10),
            _StatusRow(
              label: 'PEER / LINK STATE',
              value: _wasSent
                  ? 'Peer receipt unconfirmed'
                  : 'Peer receipt not confirmed',
            ),
            const SizedBox(height: 10),
            _StatusRow(
              label: 'BACKEND SYNC STATE',
              value: _usedV1Queue
                  ? 'Queued for backend sync'
                  : 'Backend queue status unavailable',
            ),
            const SizedBox(height: 10),
            _StatusRow(
              label: 'MESSAGE ID',
              value: widget.message.messageId,
            ),
          ],
        ),
      );

  Widget _buildDisclaimer() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.warningOrange.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: AppTheme.warningOrange.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          'Sending or queueing does not mean responders have been dispatched. Backend upload runs while this app is open when an API URL is configured.',
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 11,
            height: 1.45,
          ),
        ),
      );

  Widget _buildCalmTips() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: child,
          ),
          child: KeyedSubtree(
            key: ValueKey(_tipIndex),
            child: _Tip(
              _calmTips[_tipIndex],
              color: _tipIndex == _calmTips.length - 1
                  ? AppTheme.warningOrange
                  : null,
            ),
          ),
        ),
      );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.value});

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

class _Tip extends StatelessWidget {
  const _Tip(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: color ?? AppTheme.textSecondary,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      );
}
