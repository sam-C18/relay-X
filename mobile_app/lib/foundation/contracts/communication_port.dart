import 'dart:async';
import 'dart:typed_data';

enum TransportState { stopped, starting, ready, unavailable, failed }

class ReceivedFrame {
  const ReceivedFrame({required this.peerId, required this.payload});

  final String peerId;
  final Uint8List payload;
}

/// Contract implemented by each replaceable device-to-device transport.
abstract interface class CommunicationPort {
  Stream<ReceivedFrame> get receivedFrames;
  Stream<TransportState> get states;
  TransportState get state;
  Set<String> get connectedPeerIds;

  Future<void> start();
  Future<void> sendToPeer(String peerId, Uint8List payload);
  Future<void> broadcast(Uint8List payload);
  Future<void> stop();
}
