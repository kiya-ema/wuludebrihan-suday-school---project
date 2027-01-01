import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/user_db.dart';
import '../../services/audio_service.dart';
import '../../services/reader_settings.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

/// Full-year Sunday school Mezmur, filterable by liturgical season/feast.
class MezmurScreen extends StatefulWidget {
  const MezmurScreen({super.key});

  @override
  State<MezmurScreen> createState() => _MezmurScreenState();
}

class _MezmurScreenState extends State<MezmurScreen> {
  String? _season;
  String _query = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('መዝሙር')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SearchField(hint: 'ርዕስ፣ ግጥም ወይም መለያ ፈልግ...', onChanged: (q) => setState(() => _query = q)),
            ),
            SizedBox(
              height: 48,
              child: ContentQuery<List<MezmurSeason>>(
                load: (db) => db.seasons(),
                builder: (context, seasons) => ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _chip('ሁሉም', null),
                    for (final s in seasons) _chip(s.nameAm, s.id),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ContentQuery<List<Mezmur>>(
                keys: [_season, _query],
                load: (db) => db.mezmurList(seasonId: _season, query: _query.isEmpty ? null : _query),
                builder: (context, items) => items.isEmpty
                    ? const EmptyState(icon: Icons.music_off_outlined, message: 'ምንም መዝሙር አልተገኘም።')
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => MezmurTile(mezmur: items[i]),
                      ),
              ),
            ),
          ],
        ),
      );

  Widget _chip(String label, String? id) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FilterChip(
          label: Text(label),
          selected: _season == id,
          onSelected: (_) => setState(() => _season = id),
        ),
      );
}

class MezmurTile extends StatelessWidget {
  const MezmurTile({super.key, required this.mezmur});

  final Mezmur mezmur;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        onTap: () => showMezmurReader(context, mezmur),
        child: Row(
          children: [
            const Icon(Icons.music_note, color: AppColors.gold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mezmur.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    mezmur.lyrics.split('\n').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (mezmur.audioUrl != null) const Icon(Icons.headphones, size: 18, color: AppColors.secondaryText),
          ],
        ),
      );
}

Future<void> showMezmurReader(BuildContext context, Mezmur mezmur) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 1,
        builder: (context, controller) => MezmurReader(mezmur: mezmur, controller: controller),
      ),
    );

class MezmurReader extends StatefulWidget {
  const MezmurReader({super.key, required this.mezmur, this.controller});

  final Mezmur mezmur;
  final ScrollController? controller;

  @override
  State<MezmurReader> createState() => _MezmurReaderState();
}

class _MezmurReaderState extends State<MezmurReader> {
  bool _bookmarked = false;

  @override
  void initState() {
    super.initState();
    context.read<UserDb>().isBookmarked('mezmur', widget.mezmur.slug).then((v) {
      if (mounted) setState(() => _bookmarked = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scale = context.watch<ReaderSettings>().scale;
    final m = widget.mezmur;
    return ListView(
      controller: widget.controller,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Text(m.title, style: Theme.of(context).textTheme.titleLarge)),
            IconButton(
              tooltip: _bookmarked ? 'ምልክቱን አንሳ' : 'ምልክት አድርግ',
              icon: Icon(_bookmarked ? Icons.bookmark : Icons.bookmark_border, color: AppColors.gold),
              onPressed: () async {
                final v = await context.read<UserDb>().toggleBookmark('mezmur', m.slug, m.title);
                if (mounted) setState(() => _bookmarked = v);
              },
            ),
            const ReaderScaleButtons(),
          ],
        ),
        if (m.tags.isNotEmpty)
          Wrap(
            spacing: 6,
            children: [for (final t in m.tags) Chip(label: Text(t), visualDensity: VisualDensity.compact)],
          ),
        if (m.audioUrl != null) _AudioControls(url: m.audioUrl!),
        const Divider(height: 28),
        SelectableText(
          m.lyrics,
          style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontSize: 18 * scale, height: 1.8),
        ),
      ],
    );
  }
}

class _AudioControls extends StatelessWidget {
  const _AudioControls({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final audio = context.watch<AudioService>();
    final playing = audio.currentUrl == url && audio.isPlaying;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          FilledButton.icon(
            onPressed: () => audio.toggle(url).catchError((Object _) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('ድምፁን ማጫወት አልተቻለም።')));
              }
            }),
            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            label: Text(playing ? 'አቁም' : 'አዳምጥ'),
          ),
          const SizedBox(width: 12),
          FutureBuilder<bool>(
            future: audio.isDownloaded(url),
            builder: (context, snap) {
              if (snap.data ?? false) {
                return const Row(children: [
                  Icon(Icons.download_done, color: AppColors.success),
                  SizedBox(width: 4),
                  Text('ወርዷል'),
                ]);
              }
              if (audio.isDownloading(url)) {
                return const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2));
              }
              return OutlinedButton.icon(
                onPressed: () => audio.download(url),
                icon: const Icon(Icons.download),
                label: const Text('አውርድ'),
              );
            },
          ),
        ],
      ),
    );
  }
}
