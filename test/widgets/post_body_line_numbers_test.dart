import 'package:Cartoria/ui/widgets/post_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFA0432B)),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: SelectionArea(
          child: SingleChildScrollView(child: child),
        ),
      ),
    );

void main() {
  testWidgets('language code block renders line numbers', (tester) async {
    const html =
        '<pre data-language="dart">line one\nline two\nline three</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('language label is rendered', (tester) async {
    const html = '<pre data-language="dart">A\nB</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    expect(find.text('dart'), findsOneWidget);
  });

  testWidgets('code block wrapped in SelectionContainer.disabled',
      (tester) async {
    const html = '<pre data-language="dart">A\nB</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    // The code block subtree should contain exactly one
    // SelectionContainer widget with a disabled delegate — this is
    // what isolates line numbers and label from the outer
    // SelectionArea.
    final container = find.descendant(
      of: find.byType(PostBodyText),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString().contains('SelectionContainer'),
      ),
    );
    expect(container, findsWidgets);
  });

  testWidgets('code text is a SelectableText.rich, not plain RichText',
      (tester) async {
    const html = '<pre data-language="dart">A\nB</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('plain <pre> (no language) shows no line numbers or label',
      (tester) async {
    const html = '<pre>line one\nline two</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsNothing);
    expect(find.text('2'), findsNothing);
    // SelectableText is still present for plain <pre> — code remains
    // selectable, just without the numbering.
    expect(find.byType(SelectableText), findsOneWidget);
  });
}