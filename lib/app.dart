import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'features/home/home_screen.dart';
import 'features/paywall/paywall_screen.dart';
import 'licensing/license_controller.dart';
import 'theme/app_theme.dart';

class WuludebrihanApp extends StatefulWidget {
  const WuludebrihanApp({super.key});

  @override
  State<WuludebrihanApp> createState() => _WuludebrihanAppState();
}

class _WuludebrihanAppState extends State<WuludebrihanApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<LicenseController>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final locked = context.read<LicenseController>().isLocked;
    return MaterialApp(
      title: 'ውሉደ ብርሃን',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      navigatorKey: _navigatorKey,
      home: locked ? const PaywallScreen() : const HomeShell(),
      builder: (context, child) => LicenseGate(navigatorKey: _navigatorKey, child: child!),
    );
  }
}

/// Swaps the whole navigation stack between the reader and the paywall when
/// the license state changes, so no protected route stays reachable.
class LicenseGate extends StatefulWidget {
  const LicenseGate({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate> {
  late LicenseController _license;
  late bool _locked;

  @override
  void initState() {
    super.initState();
    _license = context.read<LicenseController>();
    _locked = _license.isLocked;
    _license.addListener(_onLicenseChanged);
  }

  @override
  void dispose() {
    _license.removeListener(_onLicenseChanged);
    super.dispose();
  }

  void _onLicenseChanged() {
    final locked = _license.isLocked;
    if (locked == _locked) return;
    _locked = locked;
    widget.navigatorKey.currentState?.pushAndRemoveUntil(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => locked ? const PaywallScreen() : const HomeShell(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
