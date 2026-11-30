import 'package:Cartoria/l10n/l10n.dart';
import 'package:Cartoria/ui/widgets/quill_bridge.dart';
import 'package:Cartoria/ui/widgets/rich_text_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('toolbar renders all expected buttons', (tester) async {
    final ctrl = quillFromHtml('<p>hello</p>');
    await tester.pumpWidget(_wrap(
      SizedBox(
        height: 300,
        child: RichTextEditor(controller: ctrl, expands: true),
      ),
    ));
    await tester.pumpAndSettle();
    // Inline
    expect(find.byIcon(Icons.format_bold), findsOneWidget);
    expect(find.byIcon(Icons.format_italic), findsOneWidget);
    expect(find.byIcon(Icons.format_underline), findsOneWidget);
    expect(find.byIcon(Icons.format_strikethrough), findsOneWidget);
    expect(find.byIcon(Icons.code), findsOneWidget);
    // Headings as text labels
    expect(find.text('H1'), findsOneWidget);
    expect(find.text('H2'), findsOneWidget);
    expect(find.text('H3'), findsOneWidget);
    // Lists and code block
    expect(find.byIcon(Icons.format_list_numbered), findsOneWidget);
    expect(find.byIcon(Icons.format_list_bulleted), findsOneWidget);
    expect(find.byIcon(Icons.checklist), findsOneWidget);
    expect(find.byIcon(Icons.data_object), findsOneWidget);
    // Colors and clear
    expect(find.byIcon(Icons.format_color_text), findsOneWidget);
    expect(find.byIcon(Icons.format_color_fill), findsOneWidget);
    expect(find.byIcon(Icons.format_clear), findsOneWidget);
    ctrl.dispose();
  });

  testWidgets('tapping bold on a selection applies the attribute',
      (tester) async {
    final ctrl = quillFromHtml('<p>hello</p>');
    await tester.pumpWidget(_wrap(
      SizedBox(
        height: 300,
        child: RichTextEditor(controller: ctrl, expands: true),
      ),
    ));
    await tester.pumpAndSettle();
    ctrl.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 5),
      quill.ChangeSource.local,
    );
    await tester.tap(find.byIcon(Icons.format_bold));
    await tester.pumpAndSettle();
    final style = ctrl.getSelectionStyle();
    expect(style.attributes.containsKey('bold'), isTrue);
    ctrl.dispose();
  });

  testWidgets('tapping H1 applies block header attribute', (tester) async {
    final ctrl = quillFromHtml('<p>hello</p>');
    await tester.pumpWidget(_wrap(
      SizedBox(
        height: 300,
        child: RichTextEditor(controller: ctrl, expands: true),
      ),
    ));
    await tester.pumpAndSettle();
    ctrl.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 0),
      quill.ChangeSource.local,
    );
    await tester.tap(find.text('H1'));
    await tester.pumpAndSettle();
    final style = ctrl.getSelectionStyle();
    expect(style.attributes.containsKey('header'), isTrue);
    ctrl.dispose();
  });
}