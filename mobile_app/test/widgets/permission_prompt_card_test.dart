import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signallost/widgets/permission_prompt_card.dart';

void main() {
  testWidgets('shows missing permission names and TURN ON action',
      (tester) async {
    var turnOnCalls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: PermissionPromptCard(
            missingPermissions: const ['Bluetooth', 'Nearby', 'Location'],
            onTurnOn: () => turnOnCalls++,
          ),
        ),
      ),
    ));

    expect(find.text('Permissions needed'), findsOneWidget);
    expect(find.text('Bluetooth · Nearby · Location'), findsOneWidget);
    expect(find.text('TURN ON'), findsOneWidget);

    await tester.tap(find.text('TURN ON'));
    await tester.pump();
    expect(turnOnCalls, 1);
  });
}
