import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kleanbotics/robot_control_page.dart';
import 'package:kleanbotics/performance_page.dart';

void main() {
  testWidgets('RobotControlPage renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RobotControlPage()));
    await tester.pumpAndSettle();
    expect(find.text('Robot control'), findsOneWidget);
  });

  testWidgets('PerformancePage renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PerformancePage()));
    await tester.pumpAndSettle();
    expect(find.text('Performance'), findsOneWidget);
  });
}