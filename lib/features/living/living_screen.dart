import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../foundations/foundations_screen.dart';

/// ክርስቲያናዊ ሕይወት: daily verse banner + categorised guidance modules.
class LivingScreen extends StatelessWidget {
  const LivingScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ክርስቲያናዊ ሕይወት')),
        body: ContentQuery<(DailyVerse?, List<LivingModule>)>(
          load: (db) async => (await db.verseOfTheDay(DateTime.now()), await db.livingModules()),
          builder: (context, data) {
            final (verse, modules) = data;
            final byCategory = <String, List<LivingModule>>{};
            for (final m in modules) {
              byCategory.putIfAbsent(m.category, () => []).add(m);
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (verse != null)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.beige,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.gold),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('የዕለቱ ጥቅስ', style: TextStyle(color: AppColors.deepBrown, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        Text('«${verse.text}»', style: const TextStyle(fontSize: 18, height: 1.6)),
                        const SizedBox(height: 8),
                        Text(verse.ref, style: const TextStyle(color: AppColors.primaryBrown)),
                      ],
                    ),
                  ),
                for (final entry in byCategory.entries) ...[
                  SectionTitle(entry.key),
                  for (final m in entry.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => LessonReader(title: m.title, body: m.body)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.spa_outlined, color: AppColors.gold),
                            const SizedBox(width: 12),
                            Expanded(child: Text(m.title)),
                            const Icon(Icons.chevron_right, color: AppColors.gold),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      );
}
