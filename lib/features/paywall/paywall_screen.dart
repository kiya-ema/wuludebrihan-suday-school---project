import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../licensing/license_api.dart';
import '../../licensing/license_controller.dart';
import '../../licensing/status_messages.dart';
import '../../payments/chapa_checkout.dart';
import '../../services/remote_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/common.dart';

/// Non-dismissible paywall shown when the trial has ended and the device has
/// no valid license. All reading routes are removed while it is visible.
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _code = TextEditingController();
  OrderInfo? _pending;
  String? _status;
  bool _busy = false;
  late final Future<Map<String, Object?>> _settings = context.read<RemoteService>().publicSettings();

  @override
  void initState() {
    super.initState();
    context.read<LicenseController>().pendingOrder().then((o) {
      if (mounted) setState(() => _pending = o);
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() action) async {
    setState(() {
      _busy = true;
      _status = null;
    });
    final status = await action();
    if (mounted) {
      setState(() {
        _busy = false;
        _status = status;
      });
    }
  }

  Future<void> _pay() async {
    final license = context.read<LicenseController>();
    if (AppConfig.chapaPublicKey.isEmpty) {
      setState(() => _status = 'not_configured');
      return;
    }
    await _run(() async {
      try {
        final order = await license.createOrder(_phone.text);
        if (!mounted) return 'network';
        setState(() => _pending = order);
        final names = _name.text.trim().split(RegExp(r'\s+'));
        startChapaCheckout(
          context,
          order: order,
          phone: _phone.text.trim(),
          firstName: names.first,
          lastName: names.length > 1 ? names.sublist(1).join(' ') : '',
          onFinished: () => unawaited(_confirm(order)),
        );
        return 'unpaid';
      } on LicenseApiException catch (e) {
        return e.offline ? 'network' : e.code;
      }
    });
  }

  Future<void> _confirm(OrderInfo order) async {
    final license = context.read<LicenseController>();
    await _run(() async {
      // The webhook may arrive a few seconds after checkout closes.
      var status = 'not_paid';
      for (var attempt = 0; attempt < 4; attempt++) {
        status = await license.completeOrder(order);
        if (status != 'not_paid' && status != 'unpaid') break;
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      return status;
    });
  }

  Future<void> _activate() => _run(() => context.read<LicenseController>().activate(_code.text));

  Future<void> _requestReset() => _run(
        () => context.read<LicenseController>().requestDeviceReset(
              _code.text.isNotEmpty ? _code.text : (_pending?.activationCode ?? ''),
              reason: 'Phone change requested from app',
            ),
      );

  @override
  Widget build(BuildContext context) {
    final license = context.watch<LicenseController>();
    final theme = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('ውሉደ ብርሃን'), automaticallyImplyLeading: false),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Icon(Icons.lock_outline, size: 56, color: AppColors.gold),
              const SizedBox(height: 12),
              Text('የሙከራ ጊዜዎ አብቅቷል', textAlign: TextAlign.center, style: theme.titleLarge),
              const SizedBox(height: 8),
              const Text(
                'ሙሉ መተግበሪያውን ለመጠቀም አንድ ጊዜ ይክፈሉ። ፈቃዱ ለአንድ ስልክ ብቻ ያገለግላል።',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.secondaryText, height: 1.5),
              ),
              FutureBuilder<Map<String, Object?>>(
                future: _settings,
                builder: (context, snap) {
                  final price = snap.data?['price_etb'];
                  if (price == null) return const SizedBox(height: 8);
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('ዋጋ፦ $price ብር', textAlign: TextAlign.center, style: theme.titleMedium),
                  );
                },
              ),
              if (license.clockTampered) ...[
                const SizedBox(height: 16),
                _Banner(
                  color: AppColors.warning,
                  text: 'የስልክዎ ሰዓት ወደ ኋላ ተቀይሯል። ትክክለኛውን ሰዓት አስተካክለው ኢንተርኔት በማገናኘት ያረጋግጡ።',
                  action: TextButton(onPressed: license.reverify, child: const Text('እንደገና አረጋግጥ')),
                ),
              ],
              if (_status != null) ...[
                const SizedBox(height: 16),
                _Banner(color: licenseStatusColor(_status!), text: licenseStatusMessage(_status!)),
              ],
              if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
              if (_pending != null) ...[
                const SectionTitle('ያልተጠናቀቀ ክፍያ'),
                AppCard(
                  color: AppColors.beige,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('የማግበሪያ ኮድዎ (ያስቀምጡት)፦'),
                      const SizedBox(height: 6),
                      SelectableText(
                        _pending!.activationCode,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 2),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () => _confirm(_pending!),
                        icon: const Icon(Icons.verified_outlined),
                        label: const Text('ክፍያውን አረጋግጥ'),
                      ),
                    ],
                  ),
                ),
              ],
              const SectionTitle('በቴሌብር / ሲቢኢ ብር / ኢ-ብር / ኤም-ፔሳ ይክፈሉ'),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
                decoration: const InputDecoration(hintText: 'የስልክ ቁጥር (09… / 07…)', prefixIcon: Icon(Icons.phone)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _name,
                decoration: const InputDecoration(hintText: 'ሙሉ ስም', prefixIcon: Icon(Icons.person_outline)),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _pay, icon: const Icon(Icons.payments_outlined), label: const Text('በChapa ይክፈሉ')),
              const SectionTitle('የማግበሪያ ኮድ አለኝ'),
              TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(hintText: 'WB-XXXX-XXXX', prefixIcon: Icon(Icons.key_outlined)),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _activate, child: const Text('አግብር')),
              if (_status == 'device_mismatch') ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _requestReset,
                  icon: const Icon(Icons.phonelink_setup),
                  label: const Text('ወደዚህ ስልክ እንዲተላለፍ ጠይቅ'),
                ),
              ],
              const SizedBox(height: 24),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smartphone),
                title: const Text('የስልክ መለያ (ለድጋፍ)'),
                subtitle: SelectableText(license.deviceId, style: const TextStyle(fontSize: 12)),
                trailing: IconButton(
                  tooltip: 'ቅዳ',
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(ClipboardData(text: license.deviceId)),
                ),
              ),
              const TelegramButton(label: 'ለእርዳታ ቴሌግራም'),
              if (AppConfig.qaResetTrial) ...[
                const SizedBox(height: 12),
                TextButton(onPressed: license.resetTrialForQa, child: const Text('QA: የሙከራ ጊዜ እንደገና ጀምር')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.text, this.action});

  final Color color;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: TextStyle(color: color == AppColors.warning ? AppColors.navy : color, height: 1.5)),
            ?action,
          ],
        ),
      );
}
