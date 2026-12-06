import 'dart:typed_data';

/// Opaque transport data emitted by a concrete manager before protocol parsing.
class RawTransportFrame {
  const RawTransportFrame({required this.peerId, required this.payload});

  final String peerId;
  final Uint8List payload;
}
