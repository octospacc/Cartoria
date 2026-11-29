import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../l10n/l10n.dart';
import '../../util/advanced_fields_validation.dart';
import '../../util/post_serialization.dart';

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
  late DateTime _createdAt;
  late final TextEditingController _createdLabel;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _parent = TextEditingController(text: widget.post.parentId ?? '');
    _quoted = TextEditingController(text: widget.post.quotedPostId ?? '');
    _quotedSpace =
        TextEditingController(text: widget.post.quotedSpaceId ?? '');
    _createdAt = widget.post.createdAt;
    _createdLabel = TextEditingController(text: formatPostDate(_createdAt));
  }

  @override
  void dispose() {
    _parent.dispose();
    _quoted.dispose();
    _quotedSpace.dispose();
    _createdLabel.dispose();
    super.dispose();
  }

  String? _validate() {
    final l = context.l10n;
    final err = validateAdvancedFields(
      postId: widget.post.id,
      spaceId: widget.space.id,
      parentId: _parent.text.trim(),
      quotedPostId: _quoted.text.trim(),
      quotedSpaceId: _quotedSpace.text.trim(),
      findPost: widget.store.findPost,
      spaceOfPost: widget.store.spaceIdForPost,
      spaceExists: (id) => widget.store.spaceById(id) != null,
    );
    switch (err) {
      case null:
        return null;
      case AdvancedFieldError.parentSelf:
        return l.postAdvancedErrParentSelf;
      case AdvancedFieldError.parentNotFound:
        return l.postAdvancedErrParentNotFound;
      case AdvancedFieldError.parentWrongSpace:
        return l.postAdvancedErrParentWrongSpace;
      case AdvancedFieldError.parentCycle:
        return l.postAdvancedErrParentCycle;
      case AdvancedFieldError.quotedNotFound:
        return l.postAdvancedErrQuotedNotFound;
      case AdvancedFieldError.quotedSpaceMissing:
        return l.postAdvancedErrQuotedSpaceMissing;
      case AdvancedFieldError.quotedSpaceNotFound:
        return l.postAdvancedErrQuotedSpaceNotFound;
    }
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
        createdAt: _createdAt,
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
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _createdLabel,
                    readOnly: true,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: 'Created at',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.event),
                  onPressed: _saving ? null : _pickCreatedAt,
                ),
              ],
            ),
            const SizedBox(height: 16),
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

  Future<void> _pickCreatedAt() async {
    final initial = _createdAt.toLocal();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365 * 100)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      _createdAt = picked.toUtc();
      _createdLabel.text = formatPostDate(_createdAt);
    });
  }
}