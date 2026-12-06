import 'dart:async';

import 'package:flutter/material.dart';

import '../foundation/contracts/communication_port.dart';
import '../foundation/contracts/network_status_monitor.dart';
import 'app_theme.dart';

class RadioHealthHeader extends StatefulWidget {
  const RadioHealthHeader({
    super.key,
    required this.blePort,
    required this.nearbyPort,
    required this.networkStatusMonitor,
    required this.bluetoothAvailable,
    required this.locationAvailable,
  });

  final CommunicationPort? blePort;
  final CommunicationPort? nearbyPort;
  final NetworkStatusMonitor networkStatusMonitor;
  final bool bluetoothAvailable;
  final bool locationAvailable;

  @override
  State<RadioHealthHeader> createState() => _RadioHealthHeaderState();
}

class _RadioHealthHeaderState extends State<RadioHealthHeader> {
  TransportState _bleState = TransportState.stopped;
  TransportState _nearbyState = TransportState.stopped;
  NetworkStatus _networkStatus = const NetworkStatus(
    reachability: Reachability.unknown,
    availableTransports: {},
  );
  StreamSubscription<TransportState>? _bleSubscription;
  StreamSubscription<TransportState>? _nearbySubscription;
  StreamSubscription<NetworkStatus>? _networkSubscription;
  Timer? _peerRefreshTimer;
  int _peerCount = 0;

  @override
  void initState() {
    super.initState();
    _bindPorts();
    _networkStatus = widget.networkStatusMonitor.current;
    _networkSubscription = widget.networkStatusMonitor.changes.listen((status) {
      if (mounted) setState(() => _networkStatus = status);
    });
    _refreshNetworkStatus();
    _peerRefreshTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _refreshPeerCount(),
    );
    _refreshPeerCount();
  }

  @override
  void didUpdateWidget(covariant RadioHealthHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.blePort != widget.blePort ||
        oldWidget.nearbyPort != widget.nearbyPort) {
      _cancelPortSubscriptions();
      _bindPorts();
      _refreshPeerCount();
    }
    if (oldWidget.networkStatusMonitor != widget.networkStatusMonitor) {
      unawaited(_networkSubscription?.cancel());
      _networkStatus = widget.networkStatusMonitor.current;
      _networkSubscription =
          widget.networkStatusMonitor.changes.listen((status) {
        if (mounted) setState(() => _networkStatus = status);
      });
      _refreshNetworkStatus();
    }
  }

  void _bindPorts() {
    _bleState = widget.blePort?.state ?? TransportState.unavailable;
    _nearbyState = widget.nearbyPort?.state ?? TransportState.unavailable;
    _bleSubscription = widget.blePort?.states.listen((state) {
      if (mounted) setState(() => _bleState = state);
    });
    _nearbySubscription = widget.nearbyPort?.states.listen((state) {
      if (mounted) setState(() => _nearbyState = state);
    });
  }

  Future<void> _refreshNetworkStatus() async {
    try {
      final status = await widget.networkStatusMonitor.refresh();
      if (mounted) setState(() => _networkStatus = status);
    } catch (_) {
      if (mounted) {
        setState(() {
          _networkStatus = const NetworkStatus(
            reachability: Reachability.unknown,
            availableTransports: {},
          );
        });
      }
    }
  }

  void _refreshPeerCount() {
    final peerIds = <String>{
      ...?widget.blePort?.connectedPeerIds,
      ...?widget.nearbyPort?.connectedPeerIds,
    };
    if (mounted && _peerCount != peerIds.length) {
      setState(() => _peerCount = peerIds.length);
    }
  }

  void _cancelPortSubscriptions() {
    unawaited(_bleSubscription?.cancel());
    unawaited(_nearbySubscription?.cancel());
    _bleSubscription = null;
    _nearbySubscription = null;
  }

  @override
  void dispose() {
    _cancelPortSubscriptions();
    unawaited(_networkSubscription?.cancel());
    _peerRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasAlerts = !widget.bluetoothAvailable ||
        !widget.locationAvailable ||
        _peerCount == 0 ||
        _bleState == TransportState.failed ||
        _nearbyState == TransportState.failed;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _TransportStatus(
                  label: 'BLE SCAN',
                  value: _transportLabel(_bleState, activeLabel: 'ACTIVE'),
                  active: _bleState == TransportState.ready,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TransportStatus(
                  label: 'NEARBY',
                  value: _transportLabel(_nearbyState, activeLabel: 'READY'),
                  active: _nearbyState == TransportState.ready,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TransportStatus(
                  label: 'PEERS',
                  value: '$_peerCount connected',
                  active: _peerCount > 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                _networkStatus.reachability == Reachability.offline
                    ? Icons.cloud_off_rounded
                    : Icons.cloud_queue_rounded,
                size: 14,
                color: _networkStatus.reachability == Reachability.offline
                    ? AppTheme.warningOrange
                    : AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                'NETWORK  ${_reachabilityLabel(_networkStatus.reachability)}',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                'BLE ADV OFF',
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (hasAlerts) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: AppTheme.borderColor),
            const SizedBox(height: 7),
            if (!widget.bluetoothAvailable)
              const _HealthMessage(
                  'Bluetooth unavailable or permission missing'),
            if (!widget.locationAvailable)
              const _HealthMessage(
                  'Location permission missing or service off'),
            if (_peerCount == 0)
              const _HealthMessage('No connected peers in range'),
            if (_bleState == TransportState.failed ||
                _nearbyState == TransportState.failed)
              const _HealthMessage('A radio transport failed to start'),
          ],
        ],
      ),
    );
  }

  String _transportLabel(TransportState state, {required String activeLabel}) {
    return switch (state) {
      TransportState.ready => activeLabel,
      TransportState.starting => 'STARTING',
      TransportState.unavailable => 'UNAVAILABLE',
      TransportState.failed => 'ERROR',
      TransportState.stopped => 'OFF',
    };
  }

  String _reachabilityLabel(Reachability reachability) {
    return switch (reachability) {
      Reachability.internet => 'INTERNET',
      Reachability.localOnly => 'LOCAL ONLY',
      Reachability.offline => 'OFFLINE',
      Reachability.unknown => 'UNKNOWN',
    };
  }
}

class _TransportStatus extends StatelessWidget {
  const _TransportStatus({
    required this.label,
    required this.value,
    required this.active,
  });

  final String label;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppTheme.successGreen : AppTheme.textMuted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppTheme.textMuted,
            fontSize: 9,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? AppTheme.textPrimary : AppTheme.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HealthMessage extends StatelessWidget {
  const _HealthMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded,
              color: AppTheme.warningOrange, size: 12),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
