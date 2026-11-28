import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gemma4_offline_voice/main.dart';

void main() {
  testWidgets('Starter workshop UI renders expected elements', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GemmaVoiceApp());
    await tester.pump();

    expect(find.text('Gemma 4 Offline Voice'), findsOneWidget);
    expect(
      find.text('Waiting for TODO 2: Load Gemma 4 E2B in _loadGemmaModel()'),
      findsOneWidget,
    );
    expect(
      find.text('Explain On-Device AI in two simple sentences.'),
      findsOneWidget,
    );
    expect(find.text('0.5x'), findsOneWidget);
    expect(find.text('Generate & Speak'), findsOneWidget);
    expect(
      find.text('Your offline response will stream here and play out loud...'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
    expect(find.byIcon(Icons.memory), findsOneWidget);

    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Generate & Speak'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });
}
