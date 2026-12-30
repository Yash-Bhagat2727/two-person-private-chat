import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:private_two_chat/main.dart';

void main() {
  testWidgets('Welcome screen requires disclosure acknowledgment before preview',
      (WidgetTester tester) async {
    await tester.pumpWidget(const PrivateTwoChatApp(firebaseReady: false));
    await tester.pumpAndSettle();

    expect(find.text('Two-Person Private Chat'), findsOneWidget);
    expect(find.text('Try UI Preview (Sample Data)'), findsOneWidget);

    // Button starts disabled until the user checks the privacy disclosure box.
    final previewButton = find.widgetWithText(
      OutlinedButton,
      'Try UI Preview (Sample Data)',
    );
    expect(tester.widget<OutlinedButton>(previewButton).onPressed, isNull);

    // Check disclosure checkbox and open UI Preview chat.
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();

    await tester.ensureVisible(previewButton);
    await tester.tap(previewButton);
    await tester.pumpAndSettle();

    expect(find.text('Alex (Sample)'), findsOneWidget);
    expect(find.text('UI Preview Mode (sample data)'), findsOneWidget);
  });
}
