import 'package:material_ui/material_ui.dart';

import '../../data/ethiopian_calendar.dart';
import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';
import '../answers/answers_screen.dart';
import '../bible/bible_screen.dart';
import '../foundations/foundations_screen.dart';
import '../gitsawe/gitsawe_screen.dart';
import '../living/living_screen.dart';
import '../mezmur/mezmur_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../sinksar/sinksar_screen.dart';

/// Bottom-navigation shell: ዋና · መዝሙር · መጽሐፍ ቅዱስ · ግጻዌ.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(
          index: _index,
          children: const [HomeScreen(), MezmurScreen(), BibleScreen(), GitsaweScreen()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'ዋና'),
            NavigationDestination(icon: Icon(Icons.music_note_outlined), selectedIcon: Icon(Icons.music_note), label: 'መዝሙር'),
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'መጽሐፍ ቅዱስ'),
            NavigationDestination(icon: Icon(Icons.event_note_outlined), selectedIcon: Icon(Icons.event_note), label: 'ግጻዌ'),
          ],
        ),
      );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static void open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final today = EthiopianDate.fromGregorian(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('ውሉደ ብርሃን'),
        actions: [
          IconButton(
            tooltip: 'ማስተካከያ',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => open(context, const SettingsScreen()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          GestureDetector(
            onTap: () => open(context, const SearchScreen()),
            child: AbsorbPointer(child: SearchField(onChanged: (_) {})),
          ),
          const SizedBox(height: 16),
          _FeastBanner(today: today),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _FeaturedCard(
                  title: 'መሠረታዊ ትምህርቶች',
                  subtitle: 'የሃይማኖት መሠረቶች',
                  icon: Icons.school_outlined,
                  onTap: () => open(context, const FoundationsScreen()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _FeaturedCard(
                  title: 'ኦርቶዶክሳዊ መልሶች',
                  subtitle: 'ጥያቄና መልስ',
                  icon: Icons.question_answer_outlined,
                  onTap: () => open(context, const AnswersScreen()),
                ),
              ),
            ],
          ),
          const SectionTitle('ክፍሎች'),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 8,
            childAspectRatio: 0.78,
            children: [
              _GridItem('መዝሙር', Icons.music_note, () => open(context, const MezmurScreen())),
              _GridItem('81 መጽሐፍ ቅዱስ', Icons.menu_book, () => open(context, const BibleScreen())),
              _GridItem('መሠረታዊ ትምህርቶች', Icons.school, () => open(context, const FoundationsScreen())),
              _GridItem('ኦርቶዶክሳዊ መልሶች', Icons.question_answer, () => open(context, const AnswersScreen())),
              _GridItem('ክርስቲያናዊ ሕይወት', Icons.favorite, () => open(context, const LivingScreen())),
              _GridItem('ስንክሳር', Icons.auto_stories, () => open(context, const SinksarScreen())),
              _GridItem('ግጻዌ', Icons.event_note, () => open(context, const GitsaweScreen())),
              _GridItem('ቴሌግራም', Icons.send, () => openTelegramChannel(context)),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeastBanner extends StatelessWidget {
  const _FeastBanner({required this.today});

  final EthiopianDate today;

  @override
  Widget build(BuildContext context) => ContentQuery<List<SinksarEntry>>(
        keys: [today],
        load: (db) => db.sinksar(today.month, today.day),
        builder: (context, entries) {
          final headline = entries.isEmpty ? null : entries.first;
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primaryBrown,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.wb_sunny_outlined, color: AppColors.gold, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '${EthiopianDate.weekdayNames[DateTime.now().weekday - 1]} · ${today.format()}',
                      style: const TextStyle(color: AppColors.beige, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  headline?.title ?? 'የዕለቱ መታሰቢያ',
                  style: const TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  headline?.summary ?? 'ለዛሬ የተመዘገበ መታሰቢያ የለም።',
                  style: const TextStyle(color: AppColors.cream, height: 1.5),
                ),
                if (entries.length > 1) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in entries.skip(1))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.deepBrown,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Text(e.title, style: const TextStyle(color: AppColors.beige, fontSize: 12)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      );
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.title, required this.subtitle, required this.icon, required this.onTap});

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        color: AppColors.beige,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primaryBrown, size: 28),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      );
}

class _GridItem extends StatelessWidget {
  const _GridItem(this.label, this.icon, this.onTap);

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(icon, color: AppColors.gold, size: 28),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppColors.navy),
            ),
          ],
        ),
      );
}
