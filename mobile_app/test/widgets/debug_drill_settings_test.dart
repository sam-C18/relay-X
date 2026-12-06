import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/foundation/testing/debug_drill_controller.dart';
import 'package:signallost/screens/settings_screen.dart';

const _localOriginId = 'synthetic-local-origin';
const _fingerprint = 'SHA-256:00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF:'
    '00:11:22:33:44:55:66:77:88:99:AA:BB:CC:DD:EE:FF';

void main() {
  test('debug controller accepts the signed fixture through coordinator',
      () async {
    final controller = await DebugDrillController.create(
      localOriginId: _localOriginId,
    );

    final messageId = await controller.simulateIncoming();

    expect(messageId, 'relayx-test-0001-incoming');
    expect(
      controller.outbox.items.map((item) => item.message.messageId),
      contains(messageId),
    );
    await controller.dispose();
  });

  testWidgets('device identity dialog shows only the public fingerprint',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(localKeyFingerprint: () async => _fingerprint),
    ));

    await tester.scrollUntilVisible(
      find.text('Device Identity'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Device Identity'));
    await tester.pumpAndSettle();

    expect(find.text(_fingerprint), findsOneWidget);
    expect(
        find.text('Private key material is never displayed.'), findsOneWidget);
    expect(find.textContaining('seed'), findsNothing);
  });

  testWidgets('incoming drill passes the fixture through coordinator to feed',
      (tester) async {
    final controller = await tester.runAsync(
      () => DebugDrillController.create(localOriginId: _localOriginId),
    );
    expect(controller, isNotNull);

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(drillController: controller),
    ));
    await tester.scrollUntilVisible(
      find.text('Simulate Incoming Test SOS'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulate Incoming Test SOS'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.text('The local SOS drill could not run.'), findsNothing);
    expect(find.text('INCOMING SOS'), findsOneWidget);
    expect(find.text('Active incoming alert'), findsOneWidget);
    expect(find.text('relayx-test-0001-incoming'), findsOneWidget);
    expect(find.textContaining('Multi-hop forwarding is deferred'),
        findsOneWidget);
    expect(_coordinatePairFinder, findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(controller!.dispose);
  });

  testWidgets('outbound drill uses fake local publisher and queue',
      (tester) async {
    final controller = await tester.runAsync(
      () => DebugDrillController.create(localOriginId: _localOriginId),
    );
    expect(controller, isNotNull);

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(drillController: controller),
    ));
    await tester.scrollUntilVisible(
      find.text('Simulate Outbound Test SOS'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulate Outbound Test SOS'));
    await tester.pumpAndSettle();

    expect(find.text('The local SOS drill could not run.'), findsNothing);
    expect(find.text('SOS DELIVERY QUEUE'), findsOneWidget);
    expect(find.text('Outbound from this device'), findsOneWidget);
    expect(find.text('relayx-test-0001-outbound'), findsOneWidget);
    expect(
        find.text('Saved locally; peer receipt not recorded'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(controller!.dispose);
  });
}

final _coordinatePairFinder = find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      RegExp(r'-?\d{1,3}\.\d{3,}\s*,\s*-?\d{1,3}\.\d{3,}')
          .hasMatch(widget.data ?? ''),
);
