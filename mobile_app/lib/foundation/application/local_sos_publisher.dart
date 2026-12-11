import '../contracts/communication_port.dart';
import '../contracts/sos_protocol.dart';
import 'local_sos_envelope_factory.dart';

/// Signs, persists and sends one confirmed local envelope unchanged to every
/// ready peer transport. Persistence is committed before any radio send.
class LocalSosPublisher {
  LocalSosPublisher({
    required SosMessageSigner signer,
    required BackendSyncQueue queue,
    required CommunicationPort communication,
    SosPayloadCodec codec = const JsonSosPayloadCodec(),
  })  : _signer = signer,
        _queue = queue,
        _communication = communication,
        _codec = codec;

  final SosMessageSigner _signer;
  final BackendSyncQueue _queue;
  final CommunicationPort _communication;
  final SosPayloadCodec _codec;

  Future<SosEnvelope> publish(ConfirmedSosMessage confirmed) async {
    final signed = await _signer.sign(confirmed.envelope);
    final result = await _queue.enqueue(signed);
    if (result == BackendSyncEnqueueResult.duplicate) return signed;
    try {
      await _communication.broadcast(_codec.encode(signed));
    } catch (_) {
      // A saved offline SOS remains valid even before a nearby peer connects.
    }
    return signed;
  }
}
