import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/user_db.dart';
import '../../services/reader_settings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

const highlightColors = <Color>[AppColors.beige, Color(0x66C69A45), Color(0x3327845A), Color(0x33D69E35)];

/// 81-book Orthodox Bible with a slide-out ማውጫ drawer.
class BibleScreen extends StatefulWidget {
  const BibleScreen({super.key, this.initialBook, this.initialChapter});

  final String? initialBook;
  final int? initialChapter;

  @override
  State<BibleScreen> createState() => _BibleScreenState();
}

class _BibleScreenState extends State<BibleScreen> {
  late String _bookId = widget.initialBook ?? 'GEN';
  late int _chapter = widget.initialChapter ?? 1;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  void _select(String bookId, int chapter) => setState(() {
        _bookId = bookId;
        _chapter = chapter;
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        key: _scaffoldKey,
        appBar: AppBar(
          title: ContentQuery<BibleBook?>(
            keys: [_bookId],
            load: (db) => db.book(_bookId),
            builder: (context, book) => Text('${book?.nameAm ?? _bookId} $_chapter'),
          ),
          leading: IconButton(
            tooltip: 'ማውጫ',
            icon: const Icon(Icons.list_alt),
            onPressed: () => _scaffoldKey.currentState!.openDrawer(),
          ),
          actions: [
            IconButton(
              tooltip: 'ፈልግ',
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => BibleSearchScreen(onOpen: _select),
              )),
            ),
            const ReaderScaleButtons(),
          ],
        ),
        drawer: BibleIndexDrawer(currentBook: _bookId, onSelect: _select),
        body: ContentQuery<List<int>>(
          keys: [_bookId],
          load: (db) => db.chapters(_bookId),
          builder: (context, chapters) {
            if (chapters.isEmpty) {
              return const EmptyState(
                icon: Icons.menu_book_outlined,
                message: 'የዚህ መጽሐፍ ጽሑፍ ገና አልተጫነም። በቀጣይ የይዘት ዝመና ይጨመራል።',
              );
            }
            final chapter = chapters.contains(_chapter) ? _chapter : chapters.first;
            return Column(
              children: [
                SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    children: [
                      for (final c in chapters)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text('$c'),
                            selected: c == chapter,
                            onSelected: (_) => _select(_bookId, c),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(child: ChapterView(bookId: _bookId, chapter: chapter)),
              ],
            );
          },
        ),
      );
}

class BibleIndexDrawer extends StatelessWidget {
  const BibleIndexDrawer({super.key, required this.currentBook, required this.onSelect});

  final String currentBook;
  final void Function(String bookId, int chapter) onSelect;

  @override
  Widget build(BuildContext context) => Drawer(
        child: SafeArea(
          child: DefaultTabController(
            length: 2,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text('ማውጫ', style: Theme.of(context).textTheme.titleLarge),
                ),
                const TabBar(tabs: [Tab(text: 'ብሉይ ኪዳን'), Tab(text: 'ሐዲስ ኪዳን')]),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final testament in ['old', 'new'])
                        ContentQuery<List<BibleBook>>(
                          load: (db) => db.books(testament: testament),
                          builder: (context, books) => ListView.builder(
                            itemCount: books.length,
                            itemBuilder: (context, i) {
                              final b = books[i];
                              return ListTile(
                                selected: b.id == currentBook,
                                selectedTileColor: AppColors.beige,
                                leading: Text('${b.sort}', style: const TextStyle(color: AppColors.gold)),
                                title: Text(b.nameAm),
                                subtitle: Text(b.nameEn, style: Theme.of(context).textTheme.bodySmall),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  onSelect(b.id, 1);
                                },
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class ChapterView extends StatefulWidget {
  const ChapterView({super.key, required this.bookId, required this.chapter});

  final String bookId;
  final int chapter;

  @override
  State<ChapterView> createState() => _ChapterViewState();
}

class _ChapterViewState extends State<ChapterView> {
  Map<int, int> _highlights = {};

  @override
  void initState() {
    super.initState();
    _loadHighlights();
  }

  @override
  void didUpdateWidget(covariant ChapterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookId != widget.bookId || oldWidget.chapter != widget.chapter) _loadHighlights();
  }

  Future<void> _loadHighlights() async {
    final h = await context.read<UserDb>().highlights(widget.bookId, widget.chapter);
    if (mounted) setState(() => _highlights = h);
  }

  Future<void> _verseActions(Verse v) async {
    final userDb = context.read<UserDb>();
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ቁጥር ${v.verse}', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < highlightColors.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: InkWell(
                        onTap: () => Navigator.pop(context, i),
                        child: CircleAvatar(
                          backgroundColor: highlightColors[i],
                          child: const Icon(Icons.brush, size: 16, color: AppColors.deepBrown),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'ማድመቂያ አንሳ',
                    onPressed: () => Navigator.pop(context, -1),
                    icon: const Icon(Icons.format_color_reset, color: AppColors.secondaryText),
                  ),
                  IconButton(
                    tooltip: 'ቅዳ',
                    onPressed: () => Navigator.pop(context, -2),
                    icon: const Icon(Icons.copy, color: AppColors.primaryBrown),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    if (choice == -2) {
      await Clipboard.setData(ClipboardData(text: '${v.text} (${v.bookId} ${v.chapter}፥${v.verse})'));
      return;
    }
    await userDb.setHighlight(v.bookId, v.chapter, v.verse, choice < 0 ? null : choice);
    await _loadHighlights();
  }

  @override
  Widget build(BuildContext context) {
    final scale = context.watch<ReaderSettings>().scale;
    return ContentQuery<List<Verse>>(
      keys: [widget.bookId, widget.chapter],
      load: (db) => db.verses(widget.bookId, widget.chapter),
      builder: (context, verses) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        itemCount: verses.length,
        itemBuilder: (context, i) {
          final v = verses[i];
          final color = _highlights[v.verse];
          return InkWell(
            onTap: () => _verseActions(v),
            child: Container(
              color: color == null ? null : highlightColors[color % highlightColors.length],
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: '${v.verse} ',
                    style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700, fontSize: 13 * scale),
                  ),
                  TextSpan(text: v.text),
                ]),
                style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontSize: 18 * scale, height: 1.75),
              ),
            ),
          );
        },
      ),
    );
  }
}

class BibleSearchScreen extends StatefulWidget {
  const BibleSearchScreen({super.key, required this.onOpen});

  final void Function(String bookId, int chapter) onOpen;

  @override
  State<BibleSearchScreen> createState() => _BibleSearchScreenState();
}

class _BibleSearchScreenState extends State<BibleSearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('መጽሐፍ ቅዱስ ፈልግ')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SearchField(autofocus: true, onChanged: (q) => setState(() => _query = q)),
            ),
            Expanded(
              child: _query.isEmpty
                  ? const EmptyState(icon: Icons.search, message: 'ቃል ወይም ሐረግ ያስገቡ።')
                  : ContentQuery<List<Verse>>(
                      keys: [_query],
                      load: (db) => db.searchVerses(_query),
                      builder: (context, verses) => verses.isEmpty
                          ? const EmptyState(icon: Icons.search_off, message: 'ምንም አልተገኘም።')
                          : ListView.builder(
                              itemCount: verses.length,
                              itemBuilder: (context, i) {
                                final v = verses[i];
                                return ListTile(
                                  title: Text(v.text, maxLines: 3, overflow: TextOverflow.ellipsis),
                                  subtitle: Text('${v.bookId} ${v.chapter}፥${v.verse}'),
                                  onTap: () {
                                    widget.onOpen(v.bookId, v.chapter);
                                    Navigator.of(context).pop();
                                  },
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      );
}
