import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../widgets/common.dart';
import '../bible/bible_screen.dart';
import '../foundations/foundations_screen.dart';
import '../mezmur/mezmur_screen.dart';

/// Global offline search across Mezmur, Bible, lessons and answers.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ፈልግ')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SearchField(autofocus: true, onChanged: (q) => setState(() => _query = q)),
            ),
            Expanded(
              child: _query.isEmpty
                  ? const EmptyState(icon: Icons.search, message: 'መዝሙር፣ ጥቅስ፣ ትምህርት ወይም ጥያቄ ይፈልጉ።')
                  : ContentQuery<SearchResults>(
                      keys: [_query],
                      load: (db) => db.searchAll(_query),
                      builder: (context, r) => r.isEmpty
                          ? const EmptyState(icon: Icons.search_off, message: 'ምንም አልተገኘም።')
                          : ListView(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              children: [
                                if (r.mezmur.isNotEmpty) const SectionTitle('መዝሙር'),
                                for (final m in r.mezmur)
                                  Padding(padding: const EdgeInsets.only(bottom: 8), child: MezmurTile(mezmur: m)),
                                if (r.verses.isNotEmpty) const SectionTitle('መጽሐፍ ቅዱስ'),
                                for (final v in r.verses)
                                  ListTile(
                                    title: Text(v.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                                    subtitle: Text('${v.bookId} ${v.chapter}፥${v.verse}'),
                                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => BibleScreen(initialBook: v.bookId, initialChapter: v.chapter),
                                    )),
                                  ),
                                if (r.lessons.isNotEmpty) const SectionTitle('ትምህርቶች'),
                                for (final l in r.lessons)
                                  ListTile(
                                    leading: const Icon(Icons.article_outlined),
                                    title: Text(l.title),
                                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => LessonReader(title: l.title, body: l.body),
                                    )),
                                  ),
                                if (r.answers.isNotEmpty) const SectionTitle('ኦርቶዶክሳዊ መልሶች'),
                                for (final a in r.answers)
                                  ListTile(
                                    leading: const Icon(Icons.help_outline),
                                    title: Text(a.question),
                                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                      builder: (_) => LessonReader(title: a.question, body: a.answer),
                                    )),
                                  ),
                                const SizedBox(height: 24),
                              ],
                            ),
                    ),
            ),
          ],
        ),
      );
}
