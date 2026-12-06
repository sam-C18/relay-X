import 'dart:async';
import 'dart:typed_data';

import '../contracts/communication_port.dart';

/// Presents independently replaceable transports as one app-level port.
class MultiTransportCommunicationPort implements CommunicationPort {
  MultiTransportCommunicationPort(List<CommunicationPort> transports)
      : _transports = List.unmodifiable(transports) {
    if (_transports.isEmpty) {
      throw ArgumentError.value(transports, 'transports', 'Must not be empty');
    }
  }

  final List<CommunicationPort> _transports;
  final StreamController<ReceivedFrame> _received =
      StreamController<ReceivedFrame>.broadcast();
  final StreamController<TransportState> _states =
      StreamController<TransportState>.broadcast();
  final List<StreamSubscription<ReceivedFrame>> _frameSubscriptions = [];
  final List<StreamSubscription<TransportState>> _stateSubscriptions = [];
  TransportState _state = TransportState.stopped;

  @override
  Stream<ReceivedFrame> get receivedFrames => _received.stream;

  @override
  Stream<TransportState> get states => _states.stream;

  @override
  TransportState get state => _state;

  @override
  Set<String> get connectedPeerIds => {
        for (final transport in _transports) ...transport.connectedPeerIds,
      };

  @override
  Future<void> start() async {
    if (_state == TransportState.ready) return;
    _setState(TransportState.starting);
    for (final transport in _transports) {
      _frameSubscriptions.add(
        transport.receivedFrames.listen(_received.add),
      );
      _stateSubscriptions.add(transport.states.listen((_) => _updateState()));
    }
    Object? firstError;
    for (final transport in _transports) {
      try {
        await transport.start();
      } catch (error) {
        firstError ??= error;
      }
    }
    if (_transports
        .any((transport) => transport.state == TransportState.ready)) {
      _updateState();
      return;
    }
    _setState(TransportState.failed);
    await _cancelSubscriptions();
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, StackTrace.current);
    }
    throw StateError('No communication transport became ready');
  }

  @override
  Future<void> sendToPeer(String peerId, Uint8List payload) async {
    final targets = _transports
        .where((transport) => transport.connectedPeerIds.contains(peerId))
        .toList(growable: false);
    if (targets.isEmpty) {
      throw StateError('No transport is connected to $peerId');
    }
    var sent = false;
    for (final target in targets) {
      try {
        await target.sendToPeer(peerId, payload);
        sent = true;
      } catch (_) {
        // A peer can be reachable over more than one transport; try each.
      }
    }
    if (!sent) {
      throw StateError('Could not send to peer $peerId');
    }
  }

  @override
  Future<void> broadcast(Uint8List payload) async {
    final ready = _transports
        .where((transport) => transport.state == TransportState.ready)
        .toList(growable: false);
    if (ready.isEmpty) throw StateError('No communication transport is ready');
    final results = await Future.wait(ready.map((transport) async {
      try {
        await transport.broadcast(payload);
        return true;
      } catch (_) {
        return false;
      }
    }));
    if (!results.contains(true)) {
      throw StateError('No communication transport delivered the broadcast');
    }
  }

  @override
  Future<void> stop() async {
    await Future.wait(_transports.map((transport) => transport.stop()));
    await _cancelSubscriptions();
    _setState(TransportState.stopped);
  }

  Future<void> dispose() async {
    await stop();
    await _received.close();
    await _states.close();
  }

  Future<void> _cancelSubscriptions() async {
    for (final subscription in _frameSubscriptions) {
      await subscription.cancel();
    }
    for (final subscription in _stateSubscriptions) {
      await subscription.cancel();
    }
    _frameSubscriptions.clear();
    _stateSubscriptions.clear();
  }

  void _updateState() {
    if (_transports
        .any((transport) => transport.state == TransportState.ready)) {
      _setState(TransportState.ready);
    } else if (_transports.any(
      (transport) => transport.state == TransportState.starting,
    )) {
      _setState(TransportState.starting);
    } else if (_transports.every(
      (transport) => transport.state == TransportState.stopped,
    )) {
      _setState(TransportState.stopped);
    } else {
      _setState(TransportState.unavailable);
    }
  }

  void _setState(TransportState value) {
    _state = value;
    _states.add(value);
  }
}
