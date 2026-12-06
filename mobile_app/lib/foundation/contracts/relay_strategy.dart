/// Relay policy is research-owned and supplied at composition time.
/// This contract intentionally contains no default algorithm.
abstract interface class RelayStrategy {
  Future<RelayDecision> decide(RelayContext context);
}

class RelayContext {
  const RelayContext({
    required this.messageId,
    required this.hopCount,
    required this.hopLimit,
    required this.expiresAt,
    required this.receivedFromPeerId,
    required this.connectedPeerIds,
  });

  final String messageId;
  final int hopCount;
  final int hopLimit;
  final DateTime expiresAt;
  final String receivedFromPeerId;
  final List<String> connectedPeerIds;
}

enum RelayDisposition { forward, doNotForward, defer }

class RelayDecision {
  const RelayDecision(
      {required this.disposition, this.targetPeerIds = const []});

  final RelayDisposition disposition;
  final List<String> targetPeerIds;
}
