/// Storage and duplicate-detection contract for SOS messages.
abstract interface class SosRepositoryContract {
  bool claimIfNew(String messageId, String? originDeviceId);
  bool isDuplicate(String messageId);
  void cacheMessage(String messageId, String? originDeviceId);
  int getRelayChainLength(String messageId);
  void addToRelayChain(String messageId, String deviceId);
  List<String> getRelayChain(String messageId);
  void clearAll();
}
