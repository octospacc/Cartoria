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
  testWidgets('background-color does not leak into foreground color',
      (tester) async {
    const html =
        '<p><span style="background-color: #FFFF00">hi</span></p>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();

    final richText = tester.widget<RichText>(find.byType(RichText).last);
    // Walk the span tree collecting any TextSpan with a backgroundColor.
    bool sawBg = false;
    richText.text.visitChildren((span) {
      if (span is TextSpan && span.style?.backgroundColor != null) {
        sawBg = true;
        // Foreground must NOT also be yellow — the two properties are
        // independent.
        expect(span.style?.color, isNot(const Color(0xFFFFFF00)));
      }
      return true;
    });
    expect(sawBg, isTrue);
  });

  testWidgets('explicit color survives ensureReadable as the same hue family',
      (tester) async {
    const html = '<p><span style="color: #D32F2F">red</span></p>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();

    final richText = tester.widget<RichText>(find.byType(RichText).last);
    Color? found;
    richText.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'red') {
        found = span.style?.color;
      }
      return true;
    });
    expect(found, isNotNull);
    // Even if corrected, red dominance must hold.
    expect(found!.r, greaterThan(found!.g));
    expect(found!.r, greaterThan(found!.b));
  });

  testWidgets('color + background-color both applied independently',
      (tester) async {
    const html =
        '<p><span style="color: #FFFFFF; background-color: #000000">x</span></p>';
    await tester.pumpWidget(_wrap(PostBodyText(html: html)));
    await tester.pumpAndSettle();
    final richText = tester.widget<RichText>(find.byType(RichText).last);
    bool ok = false;
    richText.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'x') {
        expect(span.style?.backgroundColor, const Color(0xFF000000));
        // White on black has 21:1 contrast — no correction.
        expect(span.style?.color, const Color(0xFFFFFFFF));
        ok = true;
      }
      return true;
    });
    expect(ok, isTrue);
  });
}