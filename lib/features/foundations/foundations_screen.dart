import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

/// መሠረታዊ ትምህርቶች: nested topics → structured lesson reader.
class FoundationsScreen extends StatelessWidget {
  const FoundationsScreen({super.key, this.parent});

  final Topic? parent;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(parent?.title ?? 'መሠረታዊ ትምህርቶች')),
        body: ContentQuery<(List<Topic>, List<Lesson>)>(
          keys: [parent?.id],
          load: (db) async => (
            await db.topics(parentId: parent?.id),
            parent == null ? <Lesson>[] : await db.lessons(parent!.id),
          ),
          builder: (context, data) {
            final (topics, lessons) = data;
            if (topics.isEmpty && lessons.isEmpty) {
              return const EmptyState(icon: Icons.school_outlined, message: 'ትምህርቶች ገና አልተጨመሩም።');
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final t in topics)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      color: AppColors.beige,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => FoundationsScreen(parent: t)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.folder_open, color: AppColors.primaryBrown),
                          const SizedBox(width: 12),
                          Expanded(child: Text(t.title, style: Theme.of(context).textTheme.titleMedium)),
                          const Icon(Icons.chevron_right, color: AppColors.gold),
                        ],
                      ),
                    ),
                  ),
                for (final l in lessons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => LessonReader(title: l.title, body: l.body)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.article_outlined, color: AppColors.gold),
                          const SizedBox(width: 12),
                          Expanded(child: Text(l.title)),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
}

class LessonReader extends StatelessWidget {
  const LessonReader({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), actions: const [ReaderScaleButtons()]),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [AppCard(padding: const EdgeInsets.all(20), child: MarkdownLite(body))],
        ),
      );
}
