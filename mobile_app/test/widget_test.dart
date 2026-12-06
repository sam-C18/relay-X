// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:signallost/main.dart';

void main() {
  testWidgets('SignalLost app hosts its injected home screen',
      (WidgetTester tester) async {
    await tester.pumpWidget(SignalLostApp(
      homeBuilder: (_) => const Scaffold(body: Text('Test home screen')),
    ));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('Test home screen'), findsOneWidget);
    await tester.pumpAndSettle();
  });
}
