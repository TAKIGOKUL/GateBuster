import '../models/content.dart';
import '../reader/doc_view.dart';
import '../services/saved_store.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../ui.dart';
import '../widgets/common.dart';
import 'reader_screen.dart';

enum _Filter { all, highlights, bookmarks }

/// Highlights and bookmarks, grouped by topic. Tapping one opens the topic
/// scrolled to it.
class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const SavedScreen());

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final store = SavedStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = AppColors.of(context);
        final hs = _filter == _Filter.bookmarks ? <Highlight>[] : store.highlights.toList();
        final bs = _filter == _Filter.highlights ? <Bookmark>[] : store.bookmarks.toList();

        // Group by topic, in course order where possible.
        final topicIds = <String>{...hs.map((h) => h.topicId), ...bs.map((b) => b.topicId)};
        final order = <String, int>{};
        var k = 0;
        for (final s in app.content.subjects) {
          for (final t in s.topics) {
            order[t.id] = k++;
          }
        }
        final sorted = topicIds.toList()..sort((a, b) => (order[a] ?? 1 << 20).compareTo(order[b] ?? 1 << 20));

        final body = <Widget>[
          PillToggle<_Filter>(
            items: [
              (_Filter.all, 'All'),
              (_Filter.highlights, 'Highlights'),
              (_Filter.bookmarks, 'Bookmarks'),
            ],
            value: _filter,
            onChanged: (f) => setState(() => _filter = f),
          ),
        ];

        if (sorted.isEmpty) {
          body.add(Padding(
            padding: const EdgeInsets.only(top: Space.l),
            child: GroupCard(children: [
              EmptyState(
                icon: Icons.bookmarks_outlined,
                title: store.loaded ? 'Nothing saved yet' : 'Loading…',
                message: 'Long-press a sentence in the notes to highlight it',
              ),
            ]),
          ));
        }

        for (final id in sorted) {
          final topic = app.content.topic(id);
          final subject = topic == null ? null : app.content.subject(topic.subjectId);
          final tb = bs.where((b) => b.topicId == id).toList()..sort((a, b) => a.section.compareTo(b.section));
          final th = hs.where((h) => h.topicId == id).toList()
            ..sort((a, b) => a.section != b.section ? a.section.compareTo(b.section) : a.ordinal.compareTo(b.ordinal));
          body.add(SectionLabel(
            topic?.title ?? 'Topic no longer available',
            trailing: subject == null ? null : Text(subject.title, style: TextStyle(color: c.muted, fontSize: 12.5)),
          ));
          body.add(GroupCard(children: [
            for (final b in tb)
              SettingBlock(
                icon: Icons.bookmark_rounded,
                color: c.warm,
                title: b.heading.isEmpty ? 'Section ${b.section + 1}' : b.heading,
                subtitle: 'Section ${b.section + 1}',
                onTap: topic == null ? null : () => _open(context, topic, b.section),
                trailing: IconButton(
                  tooltip: 'Remove bookmark',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => store.removeBookmark(b),
                  icon: Icon(Icons.close_rounded, size: 19, color: c.muted),
                ),
              ),
            for (final h in th) _HighlightTile(highlight: h, topic: topic),
          ]));
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Saved')),
          body: ListView(
            padding: pagePadding(context).copyWith(top: 8, bottom: pageEndSpace(context)),
            children: [CenteredColumn(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body))],
          ),
        );
      },
    );
  }

  void _open(BuildContext context, Topic topic, int section, {int? ordinal, String? anchor}) {
    Navigator.of(context).push(ReaderScreen.route(topic.id, section: section, ordinal: ordinal ?? 0, anchor: anchor));
  }
}

class _HighlightTile extends StatelessWidget {
  final Highlight highlight;
  final Topic? topic;
  const _HighlightTile({required this.highlight, required this.topic});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final h = highlight;
    final t = topic;
    final heading = t != null && h.section < t.sections.length ? t.sections[h.section].heading : null;
    return InkWell(
      onTap: t == null
          ? null
          : () => Navigator.of(context).push(ReaderScreen.route(t.id, section: h.section, ordinal: h.ordinal, anchor: h.anchor)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 44,
              margin: const EdgeInsets.only(right: 12, top: 2),
              decoration: BoxDecoration(color: ReaderColors.swatch(context, h.color), borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: ReaderColors.highlight(context, h.color),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(h.text, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.45)),
                  ),
                  if (h.note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2, right: 6),
                          child: Icon(Icons.sticky_note_2_outlined, size: 16, color: c.muted),
                        ),
                        Expanded(child: Text(h.note, style: TextStyle(color: c.muted, height: 1.4))),
                      ],
                    ),
                  ],
                  if (heading != null) ...[
                    const SizedBox(height: 4),
                    Text(heading, style: TextStyle(color: c.muted, fontSize: 12.5)),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove highlight',
              onPressed: () => SavedStore.instance.removeHighlight(h.id),
              icon: Icon(Icons.close_rounded, color: c.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small card for Home that opens the Saved screen (hidden when empty).
class SavedShortcutCard extends StatelessWidget {
  const SavedShortcutCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SavedStore.instance,
      builder: (context, _) {
        final s = SavedStore.instance;
        if (s.isEmpty) return const SizedBox.shrink();
        final c = AppColors.of(context);
        final parts = [
          if (s.highlights.isNotEmpty) plural(s.highlights.length, 'highlight'),
          if (s.bookmarks.isNotEmpty) plural(s.bookmarks.length, 'bookmark'),
        ];
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: SoftCard(
            onTap: () => Navigator.of(context).push(SavedScreen.route()),
            child: Row(
              children: [
                Icon(Icons.bookmarks_outlined, color: c.cool),
                const SizedBox(width: 14),
                Expanded(child: Text('Saved: ${parts.join(' and ')}')),
                Icon(Icons.chevron_right_rounded, color: c.muted),
              ],
            ),
          ),
        );
      },
    );
  }
}
