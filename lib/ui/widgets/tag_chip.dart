import 'package:flutter/material.dart';

/// Small pill showing `#tag`. When [onTap] is non-null the chip becomes
/// interactive: it responds to tap with the standard ink ripple, and is
/// styled identically to the passive form so its appearance doesn't
/// change depending on whether a handler is wired.
class TagChip extends StatelessWidget {
  final String tag;
  final VoidCallback? onTap;

  const TagChip({super.key, required this.tag, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '#$tag',
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
    if (onTap == null) return body;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: body,
    );
  }
}