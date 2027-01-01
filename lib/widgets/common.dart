import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../data/content_db.dart';
import '../data/content_store.dart';
import '../services/reader_settings.dart';
import '../theme/app_colors.dart';

/// Runs [load] against the active content DB and rebuilds when the DB (e.g.
/// after a content-pack update) or any of [keys] change.
class ContentQuery<T> extends StatefulWidget {
  const ContentQuery({super.key, required this.load, required this.builder, this.keys = const []});

  final Future<T> Function(ContentDb db) load;
  final Widget Function(BuildContext context, T data) builder;
  final List<Object?> keys;

  @override
  State<ContentQuery<T>> createState() => _ContentQueryState<T>();
}

class _ContentQueryState<T> extends State<ContentQuery<T>> {
  Future<T>? _future;
  ContentDb? _db;

  void _reload(ContentDb db) {
    _db = db;
    _future = widget.load(db);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final db = context.watch<ContentStore>().db;
    if (!identical(db, _db)) _reload(db);
  }

  @override
  void didUpdateWidget(covariant ContentQuery<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_listEquals(oldWidget.keys, widget.keys) && _db != null) _reload(_db!);
  }

  static bool _listEquals(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const EmptyState(icon: Icons.error_outline, message: 'ይዘቱን መጫን አልተቻለም።');
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return widget.builder(context, snapshot.data as T);
        },
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(
          children: [
            Container(width: 4, height: 18, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
            ?trailing,
          ],
        ),
      );
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: AppColors.gold),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.secondaryText)),
            ],
          ),
        ),
      );
}

/// Debounced search input (`ፈልግ...`).
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.onChanged, this.hint = 'ፈልግ...', this.autofocus = false});

  final ValueChanged<String> onChanged;
  final String hint;
  final bool autofocus;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _controller = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: widget.hint,
          prefixIcon: const Icon(Icons.search, color: AppColors.gold),
          suffixIcon: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => _controller.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: 'አጽዳ',
                    icon: const Icon(Icons.close, color: AppColors.secondaryText),
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged('');
                    },
                  ),
          ),
        ),
        onChanged: (value) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 250), () => widget.onChanged(value.trim()));
        },
        onSubmitted: (value) => widget.onChanged(value.trim()),
      );
}

/// A- / A+ reader font controls.
class ReaderScaleButtons extends StatelessWidget {
  const ReaderScaleButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<ReaderSettings>();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'ፊደል አሳንስ',
          onPressed: settings.scale <= ReaderSettings.minScale ? null : settings.decrease,
          icon: const Text('A-', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryBrown)),
        ),
        IconButton(
          tooltip: 'ፊደል አስፋ',
          onPressed: settings.scale >= ReaderSettings.maxScale ? null : settings.increase,
          icon: const Text('A+', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryBrown)),
        ),
      ],
    );
  }
}

/// Renders the tiny Markdown subset used by lessons ('## ', '- ', paragraphs).
class MarkdownLite extends StatelessWidget {
  const MarkdownLite(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scale = context.watch<ReaderSettings>().scale;
    final theme = Theme.of(context).textTheme;
    final body = theme.bodyLarge!.copyWith(height: 1.7, fontSize: 16 * scale);
    final children = <Widget>[];
    for (final block in text.split(RegExp(r'\n\s*\n'))) {
      for (final line in block.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        if (trimmed.startsWith('## ')) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 6),
            child: Text(trimmed.substring(3), style: theme.titleMedium!.copyWith(fontSize: 18 * scale)),
          ));
        } else if (trimmed.startsWith('- ')) {
          children.add(Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: body.copyWith(color: AppColors.gold)),
                Expanded(child: Text(trimmed.substring(2), style: body)),
              ],
            ),
          ));
        } else {
          children.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(trimmed, style: body)));
        }
      }
    }
    return SelectionArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

Future<void> openTelegramChannel(BuildContext context, {String? url}) async {
  final uri = Uri.parse(url ?? AppConfig.telegramChannelUrl);
  final messenger = ScaffoldMessenger.of(context);
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) messenger.showSnackBar(const SnackBar(content: Text('ቴሌግራምን መክፈት አልተቻለም።')));
}

class TelegramButton extends StatelessWidget {
  const TelegramButton({super.key, this.label = 'የቴሌግራም ቻናል ዝመና'});

  final String label;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: () => openTelegramChannel(context),
        icon: const Icon(Icons.send_rounded),
        label: Text(label),
      );
}
