import 'package:Cartoria/ui/widgets/post_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFA0432B)),
        useMaterial3: true,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  testWidgets('data-language on <pre> is detected as code language',
      (tester) async {
    const html =
        '<pre data-language="dart">void main() {}\nprint(1);</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    // Language label visible
    expect(find.text('dart'), findsOneWidget);
    // Line numbers visible: 1 and 2
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('class="language-X" on <code> is detected',
      (tester) async {
    const html =
        '<pre><code class="language-python">print(1)\nprint(2)</code></pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    expect(find.text('python'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('plain <pre> (no language) shows no line numbers',
      (tester) async {
    const html = '<pre>line one\nline two</pre>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    // No language label
    expect(find.textContaining('language'), findsNothing);
    // No line numbers — the digit '1' should not appear in the tree
    // except where explicitly present in the text.
    expect(find.text('1'), findsNothing);
    expect(find.text('2'), findsNothing);
  });
}