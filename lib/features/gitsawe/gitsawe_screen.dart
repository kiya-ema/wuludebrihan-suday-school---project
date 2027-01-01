import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/ethiopian_calendar.dart';
import '../../data/models.dart';
import '../../services/remote_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

/// ዕለታዊ ግጻዌ + notices/updates drawer with a Telegram channel button.
class GitsaweScreen extends StatefulWidget {
  const GitsaweScreen({super.key});

  @override
  State<GitsaweScreen> createState() => _GitsaweScreenState();
}

class _GitsaweScreenState extends State<GitsaweScreen> {
  DateTime _date = DateTime.now();
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  void _shift(int days) => setState(() => _date = _date.add(Duration(days: days)));

  @override
  Widget build(BuildContext context) {
    final eth = EthiopianDate.fromGregorian(_date);
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text('ግጻዌ'),
        actions: [
          IconButton(
            tooltip: 'ማስታወቂያዎች',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => _scaffoldKey.currentState!.openEndDrawer(),
          ),
        ],
      ),
      endDrawer: const NoticesDrawer(),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              IconButton(tooltip: 'ትናንት', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text(eth.format(), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
              ),
              IconButton(tooltip: 'ነገ', onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right)),
            ],
          ),
          const SizedBox(height: 8),
          ContentQuery<GitsaweReading?>(
            keys: [eth],
            load: (db) => db.gitsawe(eth.month, eth.day),
            builder: (context, r) {
              if (r == null) {
                return const EmptyState(icon: Icons.event_busy, message: 'ለዚህ ቀን ግጻዌ ገና አልተጨመረም።');
              }
              final rows = <(String, String?)>[
                ('መልእክተ ጳውሎስ', r.pauline),
                ('ካቶሊካዊ መልእክት', r.catholic),
                ('ግብረ ሐዋርያት', r.acts),
                ('ምስባክ (መዝሙር)', r.misbak),
                ('ወንጌል', r.gospel),
              ];
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (r.title != null) Text(r.title!, style: Theme.of(context).textTheme.titleLarge),
                    const Divider(height: 24),
                    for (final (label, value) in rows)
                      if (value != null && value.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.bookmark, size: 18, color: AppColors.gold),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 120,
                                child: Text(label, style: const TextStyle(color: AppColors.deepBrown, fontWeight: FontWeight.w600)),
                              ),
                              Expanded(child: Text(value)),
                            ],
                          ),
                        ),
                    if (r.note != null) Text(r.note!, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          const TelegramButton(),
        ],
      ),
    );
  }
}

class NoticesDrawer extends StatefulWidget {
  const NoticesDrawer({super.key});

  @override
  State<NoticesDrawer> createState() => _NoticesDrawerState();
}

class _NoticesDrawerState extends State<NoticesDrawer> {
  late final Future<List<Notice>> _notices = context.read<RemoteService>().notices();

  @override
  Widget build(BuildContext context) => Drawer(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('ማስታወቂያዎችና ዝመናዎች', style: Theme.of(context).textTheme.titleLarge),
              ),
              Expanded(
                child: FutureBuilder<List<Notice>>(
                  future: _notices,
                  builder: (context, snap) {
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final items = snap.data!;
                    if (items.isEmpty) {
                      return const EmptyState(icon: Icons.campaign_outlined, message: 'አዲስ ማስታወቂያ የለም።');
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final n = items[i];
                        return AppCard(
                          onTap: n.linkUrl == null
                              ? null
                              : () => launchUrl(Uri.parse(n.linkUrl!), mode: LaunchMode.externalApplication),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(n.title, style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 6),
                              Text(n.body),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const Padding(padding: EdgeInsets.all(16), child: TelegramButton()),
            ],
          ),
        ),
      );
}
