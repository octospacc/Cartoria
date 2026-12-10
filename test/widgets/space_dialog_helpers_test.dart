import 'package:Cartoria/ui/widgets/space_dialog_helpers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('showSpaceDialog re-applies the calling theme',
      (tester) async {
    // Custom theme with a distinctive primary. If the modal content uses
    // this colour, the theme was propagated; if not, it fell through to
    // the MaterialApp default.
    const customPrimary = Color(0xFF00BCD4);
    final customTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: customPrimary,
        brightness: Brightness.light,
      ),
    );

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFA0432B),
          brightness: Brightness.light,
        ),
      ),
      home: Theme(
        data: customTheme,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showSpaceDialog<void>(
                    context,
                    builder: (_) => const AlertDialog(title: Text('D')),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(dialog, isNotNull);
    // Confirm the effective theme inside the dialog is the custom one,
    // not the app default.
    final ctx = tester.element(find.byType(AlertDialog));
    expect(Theme.of(ctx).colorScheme.primary, customTheme.colorScheme.primary);
  });
}