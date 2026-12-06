import 'package:uuid/uuid.dart';

/// Generates an ID once for an original SOS. Forwarding must preserve it.
class SosMessageIdGenerator {
  SosMessageIdGenerator({Uuid uuid = const Uuid()}) : _uuid = uuid;

  final Uuid _uuid;

  String generate() => 'SOS-${_uuid.v4()}';
}
