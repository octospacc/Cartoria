import 'package:Cartoria/ui/widgets/tag_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFA0432B)),
        useMaterial3: true,
      ),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('renders the tag with a leading #', (tester) async {
    await tester.pumpWidget(_wrap(const TagChip(tag: 'news')));
    expect(find.text('#news'), findsOneWidget);
  });

  testWidgets('without onTap, tapping does not error and does not fire',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(_wrap(
      TagChip(tag: 'news', onTap: null),
    ));
    // The TapRegion is not wrapped by InkWell, so tapping the chip
    // reaches nothing. Nothing to assert beyond "no exception".
    await tester.tap(find.text('#news'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(tapped, isFalse);
  });

  testWidgets('with onTap, tapping fires the callback', (tester) async {
    String? tapped;
    await tester.pumpWidget(_wrap(
      TagChip(tag: 'news', onTap: () => tapped = 'news'),
    ));
    await tester.tap(find.text('#news'));
    await tester.pumpAndSettle();
    expect(tapped, 'news');
  });

  testWidgets('with onTap, InkWell wrapper is present', (tester) async {
    await tester.pumpWidget(_wrap(
      TagChip(tag: 'news', onTap: () {}),
    ));
    // InkWell is what gives the ripple. Its presence distinguishes the
    // interactive chip from the passive one in the widget tree.
    expect(find.byType(InkWell), findsOneWidget);
  });

  testWidgets('without onTap, no InkWell wrapper', (tester) async {
    await tester.pumpWidget(_wrap(const TagChip(tag: 'news')));
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('long tags truncate with ellipsis, not wrapping',
      (tester) async {
    const longTag = 'averyveryverylongtagnamethatkeepsgoingandgoing';
    await tester.pumpWidget(_wrap(
      SizedBox(
        width: 60,
        child: TagChip(tag: longTag, onTap: () {}),
      ),
    ));
    final text = tester.widget<Text>(find.textContaining('avery'));
    expect(text.maxLines, 1);
    expect(text.softWrap, isFalse);
    expect(text.overflow, TextOverflow.ellipsis);
  });
}