import 'package:flutter/material.dart';

/// Like [showDialog], but re-applies the nearest [Theme] to the dialog
/// content. Modal routes are inserted into the Navigator's overlay,
/// which lives above the calling screen's theme in the tree — so
/// without this, dialogs inside a space-themed screen render with the
/// app default theme.
Future<T?> showSpaceDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final theme = Theme.of(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (_) => Theme(
      data: theme,
      child: Builder(builder: builder),
    ),
  );
}

/// Same treatment for bottom sheets.
Future<T?> showSpaceSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
}) {
  final theme = Theme.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    builder: (_) => Theme(
      data: theme,
      child: Builder(builder: builder),
    ),
  );
}