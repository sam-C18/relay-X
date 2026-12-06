import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/application/sos_message_id_generator.dart';

void main() {
  test('generated SOS IDs have UUID v4 format and are unique', () {
    final generator = SosMessageIdGenerator();
    final ids = List.generate(1000, (_) => generator.generate());
    final pattern = RegExp(
      r'^SOS-[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    expect(ids, everyElement(matches(pattern)));
    expect(ids.toSet(), hasLength(ids.length));
  });
}
