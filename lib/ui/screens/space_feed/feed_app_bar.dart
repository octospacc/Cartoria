part of '../space_feed.dart';

extension _FeedAppBarExt on _SpaceFeedScreenState {
  PreferredSizeWidget _buildAppBar() {
    final l = context.l10n;
    if (_selectionMode) {
      return AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: l.feedExitSelection,
          onPressed: _exitSelectionMode,
        ),
        title: Text(
          _selectedPostIds.isEmpty
              ? l.feedSelectPosts
              : l.feedSelectedCount(_selectedPostIds.length),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_all_outlined),
            tooltip: l.feedCopySelected,
            onPressed: _selectedPostIds.isEmpty
                ? null
                : () => _copySelectedPosts(includeDate: false),
          ),
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: l.feedCopySelectedWithDates,
            onPressed: _selectedPostIds.isEmpty
                ? null
                : () => _copySelectedPosts(includeDate: true),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l.feedDeleteSelected,
            onPressed: _selectedPostIds.isEmpty ? null : _deleteSelectedPosts,
          ),
        ],
      );
    }

    return AppBar(
      leading: _searchActive
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: l.feedSearchClose,
              onPressed: () => _setStateSafe(() {
                _searchCtrl.clear();
                _searchActive = false;
                _searchDateRange = null;
                _searchKindFilter = null;
                _searchTagFilter.clear();
              }),
            )
          : Tooltip(
              message: l.feedBackTooltip,
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                onLongPress: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                child: const SizedBox(
                  width: kToolbarHeight,
                  height: kToolbarHeight,
                  child: Icon(Icons.arrow_back),
                ),
              ),
            ),
      title: _searchActive
          ? TextField(
              controller: _searchCtrl,
              focusNode: _searchFocusNode,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: l.feedSearchHint,
                border: InputBorder.none,
              ),
              onChanged: (_) => _setStateSafe(() {}),
            )
          : Text('${_space.icon} ${_space.name}'),
            actions: _searchActive
          ? [
              if (_searchCtrl.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l.feedSearchClear,
                  onPressed: () => _setStateSafe(_searchCtrl.clear),
                ),
            ]
          : [
              IconButton(
                icon: const Icon(Icons.checklist),
                tooltip: l.feedSelect,
                onPressed: () => _enterSelectionMode(),
              ),
              IconButton(
                icon: const Icon(Icons.search),
                tooltip: l.feedSearchHint,
                onPressed: () => _openSearch(),
              ),
              IconButton(
                icon: const Icon(Icons.folder),
                tooltip: l.feedDrive,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DriveScreen(
                      store: widget.store,
                      space: _space,
                      onViewPostInFeed: (postId) {
                        Navigator.of(context).pop();
                        Future.delayed(const Duration(milliseconds: 400), () {
                          if (mounted) _scrollToPost(postId);
                        });
                      },
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'stats') {
                    SpaceStatsDialog.show(context, widget.store, _space);
                  }
                  if (v == 'edit') _editSpace();
                  if (v == 'import') _importFile();
                  if (v == 'import-source') _pastePostSource();
                  if (v == 'export') {
                    exportSpaceZip(context, widget.store, _space);
                  }
                  if (v == 'delete') _deleteSpace();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: 'stats', child: Text(l.spacesStatistics)),
                  PopupMenuItem(value: 'edit', child: Text(l.spacesEdit)),
                  PopupMenuItem(
                      value: 'import', child: Text(l.feedMenuImport)),
                  PopupMenuItem(
                      value: 'import-source',
                      child: Text(l.feedMenuImportSource)),
                  PopupMenuItem(value: 'export', child: Text(l.spacesExport)),
                  PopupMenuItem(value: 'delete', child: Text(l.spacesDelete)),
                ],
              ),
            ],
    );
  }

  void _openSearch() {
    _setStateSafe(() => _searchActive = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  /// Opens search pre-filtered to [tag]. Clears any previous query and
  /// other filters so the result is unambiguous: "posts in this space
  /// tagged #tag". If the user was already in search mode, this
  /// replaces the current filter set rather than merging — the chip's
  /// affordance is "show me this tag", and merging would silently add
  /// constraints the user didn't ask for.
  void _openSearchWithTag(String tag) {
    _setStateSafe(() {
      _searchCtrl.clear();
      _searchTagFilter
        ..clear()
        ..add(tag);
      _searchDateRange = null;
      _searchKindFilter = null;
      _searchActive = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  Future<void> _pickSearchDateRange() async {
    final picked = await showDateRangeCalendar(
      context,
      store: widget.store,
      space: _space,
      initial: _searchDateRange,
    );
    if (picked == null) return;
    if (!mounted) return;
    _setStateSafe(() => _searchDateRange = picked);
  }
}

/// Horizontal row of filters shown below the search AppBar. Every
/// filter is a chip — nothing is hidden behind a menu.
class _SearchFilterBar extends StatelessWidget {
  final VaultStore store;
  final Space space;
  final PostKind? kindFilter;
  final Set<String> tagFilter;
  final DateTimeRange? dateRange;
  final ValueChanged<PostKind?> onKindChanged;
  final void Function(Set<String> tags) onTagsChanged;
  final VoidCallback onPickDate;
  final VoidCallback onClearDate;
  final VoidCallback onClearAll;

  const _SearchFilterBar({
    required this.store,
    required this.space,
    required this.kindFilter,
    required this.tagFilter,
    required this.dateRange,
    required this.onKindChanged,
    required this.onTagsChanged,
    required this.onPickDate,
    required this.onClearDate,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;

    final allTags = <String>{};
    final tagCounts = <String, int>{};
    for (final p in store.postsForSpace(space.id)) {
      for (final t in p.tags) {
        allTags.add(t);
        tagCounts[t] = (tagCounts[t] ?? 0) + 1;
      }
    }
    final sortedTags = allTags.toList()
      ..sort((a, b) {
        final cmp =
            (tagCounts[b] ?? 0).compareTo(tagCounts[a] ?? 0);
        return cmp != 0 ? cmp : a.compareTo(b);
      });
    final anyFilter = kindFilter != null ||
        tagFilter.isNotEmpty ||
        dateRange != null;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            _kindChip(l, null, l.searchFilterAll),
            const SizedBox(width: 6),
            _kindChip(l, PostKind.note, l.composerNote),
            const SizedBox(width: 6),
            _kindChip(l, PostKind.bookmark, l.composerLink),
            const SizedBox(width: 8),
            const _ChipDivider(),
            const SizedBox(width: 8),
            InputChip(
              avatar: Icon(
                dateRange != null
                    ? Icons.date_range
                    : Icons.date_range_outlined,
                size: 16,
              ),
              label: Text(
                dateRange == null
                    ? l.searchFilterDateAny
                    : '${_fmtDate(dateRange!.start)} – '
                        '${_fmtDate(dateRange!.end)}',
              ),
              onPressed: onPickDate,
              onDeleted: dateRange == null ? null : onClearDate,
              deleteIcon: const Icon(Icons.close, size: 16),
            ),
            if (sortedTags.isNotEmpty) ...[
              const SizedBox(width: 8),
              const _ChipDivider(),
              const SizedBox(width: 8),
            ],
            if (tagFilter.isNotEmpty) ...[
              TextButton(
                onPressed: () => onTagsChanged({}),
                child: Text(l.searchFilterClearTags),
              ),
              const SizedBox(width: 4),
            ],
            for (final tag in sortedTags) ...[
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text('#$tag (${tagCounts[tag]})'),
                  selected: tagFilter.contains(tag),
                  onSelected: (v) {
                    final next = {...tagFilter};
                    if (v) {
                      next.add(tag);
                    } else {
                      next.remove(tag);
                    }
                    onTagsChanged(next);
                  },
                ),
              ),
            ],
            if (anyFilter) ...[
              const SizedBox(width: 4),
              TextButton(
                onPressed: onClearAll,
                child: Text(l.searchFilterClear),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kindChip(AppLocalizations l, PostKind? kind, String label) {
    final selected = kindFilter == kind;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onKindChanged(kind),
    );
  }

  static String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _ChipDivider extends StatelessWidget {
  const _ChipDivider();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: VerticalDivider(
        width: 1,
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
    );
  }
}