import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../data/content_store.dart';
import '../../licensing/license_controller.dart';
import '../../licensing/status_messages.dart';
import '../../services/content_pack_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _checking = false;

  Future<void> _checkContent() async {
    final service = context.read<ContentPackService>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _checking = true);
    final result = await service.checkAndInstall();
    if (!mounted) return;
    setState(() => _checking = false);
    messenger.showSnackBar(SnackBar(
      content: Text(switch (result) {
        PackCheckResult.updated => 'ይዘቱ ተዘምኗል።',
        PackCheckResult.upToDate => 'ይዘቱ የቅርብ ጊዜው ነው።',
        PackCheckResult.requiresAppUpdate => 'አዲሱን ይዘት ለማግኘት መተግበሪያውን ያዘምኑ (ቴሌግራም)።',
        PackCheckResult.unavailable => 'የይዘት ዝመና አሁን አይገኝም።',
        PackCheckResult.failed => 'ዝመናውን ማውረድ አልተቻለም።',
      }),
    ));
  }

  Future<void> _reverify() async {
    final license = context.read<LicenseController>();
    final messenger = ScaffoldMessenger.of(context);
    final status = await license.reverify();
    messenger.showSnackBar(SnackBar(content: Text(licenseStatusMessage(status ?? 'network'))));
  }

  @override
  Widget build(BuildContext context) {
    final license = context.watch<LicenseController>();
    final store = context.watch<ContentStore>();
    final stateLabel = switch (license.state) {
      LicenseState.licensed => 'ተከፍቷል (ፈቃድ አለ)',
      LicenseState.trial => 'የሙከራ ጊዜ · ${license.trialRemaining.inSeconds} ሰከንድ ቀርቷል',
      LicenseState.locked => 'ተቆልፏል',
      LicenseState.qaUnlocked => 'QA: ቁልፍ ጠፍቷል',
      LicenseState.loading => '…',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('ማስተካከያ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SectionTitle('ፈቃድ'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      license.isLicensed ? Icons.verified : Icons.hourglass_bottom,
                      color: license.isLicensed ? AppColors.success : AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(stateLabel, style: const TextStyle(fontWeight: FontWeight.w600))),
                  ],
                ),
                if (license.activationCode != null) ...[
                  const SizedBox(height: 8),
                  SelectableText('የማግበሪያ ኮድ፦ ${license.activationCode}'),
                ],
                if (license.receipt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'ከመስመር ውጭ እስከ፦ ${license.receipt!.expiresAt.toLocal().toString().substring(0, 16)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text('የስልክ መለያ፦ ${license.deviceId}', style: Theme.of(context).textTheme.bodySmall),
                    ),
                    IconButton(
                      tooltip: 'ቅዳ',
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () => Clipboard.setData(ClipboardData(text: license.deviceId)),
                    ),
                  ],
                ),
                if (license.isLicensed)
                  OutlinedButton(onPressed: _reverify, child: const Text('ፈቃዱን አሁን አረጋግጥ')),
                if (AppConfig.qaResetTrial)
                  TextButton(onPressed: license.resetTrialForQa, child: const Text('QA: የሙከራ ጊዜ እንደገና ጀምር')),
              ],
            ),
          ),
          const SectionTitle('ይዘት'),
          AppCard(
            child: Row(
              children: [
                Expanded(child: Text('የይዘት ስሪት፦ ${store.contentVersion}')),
                _checking
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : OutlinedButton(onPressed: _checkContent, child: const Text('ዝመና ፈልግ')),
              ],
            ),
          ),
          const SectionTitle('ስለ መተግበሪያው'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ውሉደ ብርሃን ሰንበት ትምህርት ቤት · ስሪት ${AppConfig.appVersion} (${AppConfig.appBuild})'),
                if (AppConfig.isQaBuild)
                  const Text('QA build', style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                const TelegramButton(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
