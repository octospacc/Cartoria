import 'package:flutter/material.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../../l10n/l10n.dart';
import '../widgets/escape_back.dart';
import 'space_feed.dart';

/// Cross-space search. Simple substring match on plaintext, title,
/// description, URL, tags, filenames. Results are grouped by space.
class GlobalSearchScreen extends StatefulWidget {
  final VaultStore store;
  const GlobalSearchScreen({super.key, required this.store});

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<Post> _matches() {
    final terms = _query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (terms.isEmpty) return const [];
    final out = <Post>[];
    for (final s in widget.store.spaces) {
      for (final p in widget.store.postsForSpace(s.id)) {
        final hay = _haystack(p, s.id);
        if (terms.every(hay.contains)) out.add(p);
      }
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  String _haystack(Post p, String spaceId) {
    final buf = StringBuffer();
    buf.write(p.plaintext);
    buf.write(' ');
    if (p.title != null) buf.write('${p.title} ');
    if (p.description != null) buf.write('${p.description} ');
    if (p.url != null) buf.write('${p.url} ');
    for (final t in p.tags) {
      buf.write('$t ');
    }
    for (final fid in p.fileIds) {
      final f = widget.store.fileById(spaceId, fid);
      if (f != null) buf.write('${f.name} ');
    }
    return buf.toString().toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final posts = _query.isEmpty ? const <Post>[] : _matches();

    return EscapeBack(
      child: Scaffold(
        appBar: AppBar(
          leading: const CloseButton(),
          title: TextField(
            controller: _ctrl,
            focusNode: _focus,
            decoration: InputDecoration(
              hintText: l.globalSearchHint,
              border: InputBorder.none,
            ),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        body: _query.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l.globalSearchPrompt,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            : posts.isEmpty
                ? Center(
                    child: Text(l.feedSearchNoResults(_query)),
                  )
                : ListView.separated(
                    itemCount: posts.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final p = posts[i];
                      final spaceId = widget.store.spaceIdForPost(p.id)!;
                      final space = widget.store.spaceById(spaceId);
                      return ListTile(
                        leading: Text(space?.icon ?? '📓',
                            style: const TextStyle(fontSize: 20)),
                        title: Text(
                          p.plaintext.isNotEmpty
                              ? p.plaintext
                              : (p.title ?? p.url ?? p.id),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text('${space?.name ?? spaceId} · '
                            '${p.formattedCreatedAt}'),
                        onTap: space == null
                            ? null
                            : () {
                                Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => SpaceFeedScreen(
                                      store: widget.store,
                                      space: space,
                                      initialPostId: p.id,
                                    ),
                                  ),
                                );
                              },
                      );
                    },
                  ),
      ),
    );
  }
}