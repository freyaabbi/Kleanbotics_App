// Basic smoke test: the Kleanbotics app boots to its splash screen.

import 'package:flutter_test/flutter_test.dart';

import 'package:kleanbotics/main.dart';
import 'package:kleanbotics/splash_page.dart';

void main() {
  testWidgets('App boots to the splash screen', (WidgetTester tester) async {
    // Build the app and trigger the first frame (splash animation starts).
    await tester.pumpWidget(const KleanboticsApp());
    await tester.pump();

    // The root should render the MaterialApp and land on the splash page.
    expect(find.byType(KleanboticsApp), findsOneWidget);
    expect(find.byType(SplashPage), findsOneWidget);
  });
}