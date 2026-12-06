import 'dart:async';
import 'dart:typed_data';

import '../contracts/communication_port.dart';

class SentFrame {
  const SentFrame({required this.peerId, required this.payload});

  final String? peerId;
  final Uint8List payload;
}

/// In-memory communication fake. Incoming frames are injected explicitly;
/// sent frames are captured for assertions without radio or platform plugins.
class MockCommunicationPort implements CommunicationPort {
  final StreamController<ReceivedFrame> _received =
      StreamController<ReceivedFrame>.broadcast();
  final StreamController<TransportState> _states =
      StreamController<TransportState>.broadcast();
  final List<SentFrame> sentFrames = [];
  final Set<String> _connectedPeerIds = {};
  TransportState _state = TransportState.stopped;
  int activeReceiveSubscriptions = 0;

  @override
  Stream<ReceivedFrame> get receivedFrames => Stream<ReceivedFrame>.multi(
        (controller) {
          activeReceiveSubscriptions++;
          final source = _received.stream.listen(
            controller.add,
            onError: (Object error, StackTrace stackTrace) =>
                controller.addError(error, stackTrace),
            onDone: controller.close,
          );
          controller.onCancel = () async {
            activeReceiveSubscriptions--;
            await source.cancel();
          };
        },
      );

  @override
  Stream<TransportState> get states => _states.stream;

  @override
  TransportState get state => _state;

  @override
  Set<String> get connectedPeerIds => Set.unmodifiable(_connectedPeerIds);

  @override
  Future<void> start() async => _setState(TransportState.ready);

  @override
  Future<void> sendToPeer(String peerId, Uint8List payload) async {
    _ensureReady();
    sentFrames
        .add(SentFrame(peerId: peerId, payload: Uint8List.fromList(payload)));
  }

  @override
  Future<void> broadcast(Uint8List payload) async {
    _ensureReady();
    sentFrames
        .add(SentFrame(peerId: null, payload: Uint8List.fromList(payload)));
  }

  void injectIncoming(String peerId, Uint8List payload) {
    _ensureReady();
    _connectedPeerIds.add(peerId);
    _received.add(ReceivedFrame(
      peerId: peerId,
      payload: Uint8List.fromList(payload),
    ));
  }

  void addConnectedPeer(String peerId) => _connectedPeerIds.add(peerId);

  @override
  Future<void> stop() async => _setState(TransportState.stopped);

  Future<void> dispose() async {
    await _received.close();
    await _states.close();
  }

  void _setState(TransportState value) {
    _state = value;
    _states.add(value);
  }

  void _ensureReady() {
    if (_state != TransportState.ready) {
      throw StateError('Communication port is not ready');
    }
  }
}
