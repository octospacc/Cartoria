import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../l10n/l10n.dart';

Future<Post?> showAdvancedFieldsDialog(
  BuildContext context,
  VaultStore store,
  Space space,
  Post post,
) {
  return showDialog<Post>(
    context: context,
    builder: (_) => _AdvancedFieldsDialog(
      store: store,
      space: space,
      post: post,
    ),
  );
}

class _AdvancedFieldsDialog extends StatefulWidget {
  final VaultStore store;
  final Space space;
  final Post post;
  const _AdvancedFieldsDialog({
    required this.store,
    required this.space,
    required this.post,
  });

  @override
  State<_AdvancedFieldsDialog> createState() => _AdvancedFieldsDialogState();
}

class _AdvancedFieldsDialogState extends State<_AdvancedFieldsDialog> {
  late final TextEditingController _parent;
  late final TextEditingController _quoted;
  late final TextEditingController _quotedSpace;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _parent = TextEditingController(text: widget.post.parentId ?? '');
    _quoted = TextEditingController(text: widget.post.quotedPostId ?? '');
    _quotedSpace =
        TextEditingController(text: widget.post.quotedSpaceId ?? '');
  }

  @override
  void dispose() {
    _parent.dispose();
    _quoted.dispose();
    _quotedSpace.dispose();
    super.dispose();
  }

  String? _validate() {
    final l = context.l10n;
    final parentId = _parent.text.trim();
    final quotedId = _quoted.text.trim();
    final quotedSpaceId = _quotedSpace.text.trim();

    if (parentId.isNotEmpty) {
      if (parentId == widget.post.id) return l.postAdvancedErrParentSelf;
      final parent = widget.store.findPost(parentId);
      if (parent == null) return l.postAdvancedErrParentNotFound;
      if (widget.store.spaceIdForPost(parentId) != widget.space.id) {
        return l.postAdvancedErrParentWrongSpace;
      }
      // Cycle detection: walk up from the proposed parent; must not reach
      // this post.
      final visited = <String>{};
      String? cur = parentId;
      while (cur != null && visited.add(cur)) {
        if (cur == widget.post.id) {
          return l.postAdvancedErrParentCycle;
        }
        cur = widget.store.findPost(cur)?.parentId;
      }
    }

    if (quotedSpaceId.isNotEmpty && quotedId.isEmpty) {
      return l.postAdvancedErrQuotedSpaceMissing;
    }
    if (quotedId.isNotEmpty) {
      final qp = widget.store.findPost(quotedId);
      if (qp == null) return l.postAdvancedErrQuotedNotFound;
      final expectedSpaceId = quotedSpaceId.isEmpty
          ? widget.space.id
          : quotedSpaceId;
      if (widget.store.spaceIdForPost(quotedId) != expectedSpaceId) {
        return l.postAdvancedErrQuotedNotFound;
      }
    }
    if (quotedSpaceId.isNotEmpty &&
        widget.store.spaceById(quotedSpaceId) == null) {
      return l.postAdvancedErrQuotedSpaceNotFound;
    }

    return null;
  }

  Future<void> _save() async {
    final l = context.l10n;
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await widget.store.updatePostAdvanced(
        spaceId: widget.space.id,
        postId: widget.post.id,
        parentId: _parent.text.trim().isEmpty
            ? null
            : _parent.text.trim(),
        quotedPostId: _quoted.text.trim().isEmpty
            ? null
            : _quoted.text.trim(),
        quotedSpaceId: _quotedSpace.text.trim().isEmpty
            ? null
            : _quotedSpace.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.postAdvancedSaved)),
      );
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text(l.postAdvancedTitle),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: theme.colorScheme.onErrorContainer,
                    fontSize: 12,
                  ),
                ),
              ),
            TextField(
              controller: _parent,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: l.postAdvancedParentLabel,
                helperText: l.postAdvancedParentHelper,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _quoted,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: l.postAdvancedQuotedLabel,
                helperText: l.postAdvancedQuotedHelper,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _quotedSpace,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: l.postAdvancedQuotedSpaceLabel,
                helperText: l.postAdvancedQuotedSpaceHelper,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l.commonSave),
        ),
      ],
    );
  }
}