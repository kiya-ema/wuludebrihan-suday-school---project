import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../services/remote_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

/// ኦርቶዶክሳዊ መልሶች: reviewed offline Q&A + moderated community questions.
class AnswersScreen extends StatefulWidget {
  const AnswersScreen({super.key});

  @override
  State<AnswersScreen> createState() => _AnswersScreenState();
}

class _AnswersScreenState extends State<AnswersScreen> {
  String? _category;
  String _query = '';
  late Future<List<CommunityQuestion>> _community;

  @override
  void initState() {
    super.initState();
    _community = context.read<RemoteService>().approvedQuestions();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ኦርቶዶክሳዊ መልሶች')),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.primaryBrown,
          foregroundColor: AppColors.white,
          onPressed: () => showDialog<void>(context: context, builder: (_) => const AskQuestionDialog()),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('ጥያቄ ይጠይቁ'),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SearchField(onChanged: (q) => setState(() => _query = q)),
            ),
            SizedBox(
              height: 48,
              child: ContentQuery<List<AnswerCategory>>(
                load: (db) => db.answerCategories(),
                builder: (context, cats) => ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _chip('ሁሉም', null),
                    for (final c in cats) _chip(c.title, c.id),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ContentQuery<List<Answer>>(
                keys: [_category, _query],
                load: (db) => db.answers(categoryId: _category, query: _query.isEmpty ? null : _query),
                builder: (context, answers) => ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    for (final a in answers) _QaCard(question: a.question, answer: a.answer, refs: a.refs),
                    if (answers.isEmpty) const EmptyState(icon: Icons.search_off, message: 'ምንም መልስ አልተገኘም።'),
                    if (_category == null && _query.isEmpty)
                      FutureBuilder<List<CommunityQuestion>>(
                        future: _community,
                        builder: (context, snap) {
                          final items = snap.data ?? const [];
                          if (items.isEmpty) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SectionTitle('ከምእመናን የተጠየቁ (በመምህራን የተመለሱ)'),
                              for (final q in items) _QaCard(question: q.question, answer: q.answer, refs: ''),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _chip(String label, String? id) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FilterChip(label: Text(label), selected: _category == id, onSelected: (_) => setState(() => _category = id)),
      );
}

class _QaCard extends StatelessWidget {
  const _QaCard({required this.question, required this.answer, required this.refs});

  final String question;
  final String answer;
  final String refs;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          child: ExpansionTile(
            shape: const Border(),
            leading: const Icon(Icons.help_outline, color: AppColors.gold),
            title: Text(question, style: const TextStyle(fontWeight: FontWeight.w600)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MarkdownLite(answer),
              if (refs.isNotEmpty) Text('ማጣቀሻ፦ $refs', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      );
}

class AskQuestionDialog extends StatefulWidget {
  const AskQuestionDialog({super.key});

  @override
  State<AskQuestionDialog> createState() => _AskQuestionDialogState();
}

class _AskQuestionDialogState extends State<AskQuestionDialog> {
  final _question = TextEditingController();
  final _name = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _question.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_question.text.trim().length < 5) return;
    setState(() => _sending = true);
    final ok = await context.read<RemoteService>().submitQuestion(_question.text, name: _name.text);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'ጥያቄዎ ደርሷል። በመምህራን ከተገመገመ በኋላ መልሱ ይታተማል።'
          : 'ጥያቄውን መላክ አልተቻለም። የኢንተርኔት ግንኙነትዎን ያረጋግጡ።'),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('ጥያቄ ይጠይቁ'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _question,
              maxLines: 4,
              maxLength: 2000,
              decoration: const InputDecoration(hintText: 'ጥያቄዎን ይጻፉ...'),
            ),
            TextField(controller: _name, maxLength: 80, decoration: const InputDecoration(hintText: 'ስም (አማራጭ)')),
            const Text(
              'ጥያቄዎች በሰንበት ትምህርት ቤቱ መምህራን ተገምግመው ይመለሳሉ።',
              style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('ተው')),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('ላክ'),
          ),
        ],
      );
}
