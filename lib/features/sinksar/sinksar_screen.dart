import 'package:material_ui/material_ui.dart';

import '../../data/ethiopian_calendar.dart';
import '../../data/models.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

/// ስንክሳር: Ethiopic month/day selector + daily commemoration cards.
class SinksarScreen extends StatefulWidget {
  const SinksarScreen({super.key});

  @override
  State<SinksarScreen> createState() => _SinksarScreenState();
}

class _SinksarScreenState extends State<SinksarScreen> {
  final _today = EthiopianDate.fromGregorian(DateTime.now());
  late int _month = _today.month;
  late int _day = _today.day;

  @override
  Widget build(BuildContext context) {
    final days = EthiopianDate.daysInMonth(_today.year, _month);
    return Scaffold(
      appBar: AppBar(title: const Text('ስንክሳር')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: DropdownButtonFormField<int>(
              initialValue: _month,
              decoration: const InputDecoration(labelText: 'ወር'),
              items: [
                for (var m = 1; m <= 13; m++)
                  DropdownMenuItem(value: m, child: Text(EthiopianDate.monthNames[m - 1])),
              ],
              onChanged: (m) => setState(() {
                _month = m!;
                _day = _day.clamp(1, EthiopianDate.daysInMonth(_today.year, _month));
              }),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: days,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ChoiceChip(
                  label: Text('${i + 1}'),
                  selected: _day == i + 1,
                  onSelected: (_) => setState(() => _day = i + 1),
                ),
              ),
            ),
          ),
          Expanded(
            child: ContentQuery<List<SinksarEntry>>(
              keys: [_month, _day],
              load: (db) => db.sinksar(_month, _day),
              builder: (context, entries) => entries.isEmpty
                  ? const EmptyState(icon: Icons.auto_stories_outlined, message: 'ለዚህ ቀን ስንክሳር ገና አልተጨመረም።')
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          '${EthiopianDate.monthNames[_month - 1]} $_day',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        for (final e in entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AppCard(
                              color: e.isMajorFeast ? AppColors.beige : null,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        e.isMajorFeast ? Icons.star : Icons.brightness_low,
                                        color: AppColors.gold,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(e.title, style: Theme.of(context).textTheme.titleMedium),
                                      ),
                                      if (e.isMonthly)
                                        const Text('ወርኃዊ', style: TextStyle(fontSize: 12, color: AppColors.secondaryText)),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(e.summary, style: const TextStyle(height: 1.6)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
