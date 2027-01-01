import 'package:chapasdk/chapasdk.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../licensing/license_api.dart';
import '../theme/app_colors.dart';

/// Opens Chapa native checkout (Telebirr, CBE Birr, E-Birr, M-Pesa) for a
/// server-created order. Only the Chapa *public* key is used here; payment is
/// confirmed server-side by the verify-payment / chapa-webhook functions.
void startChapaCheckout(
  BuildContext context, {
  required OrderInfo order,
  required String phone,
  required String firstName,
  required String lastName,
  String? email,
  required void Function() onFinished,
}) {
  Chapa.paymentParameters(
    context: context,
    publicKey: AppConfig.chapaPublicKey,
    currency: order.currency,
    amount: order.amount.toString(),
    email: (email == null || email.trim().isEmpty) ? 'no-reply@wuludebrihan.app' : email.trim(),
    phone: phone,
    firstName: firstName.trim().isEmpty ? 'Wuludebrihan' : firstName.trim(),
    lastName: lastName.trim().isEmpty ? 'Member' : lastName.trim(),
    txRef: order.txRef,
    title: 'ውሉደ ብርሃን',
    desc: 'Wuludebrihan app license',
    namedRouteFallBack: '',
    nativeCheckout: true,
    showPaymentMethodsOnGridView: true,
    availablePaymentMethods: const ['telebirr', 'cbebirr', 'ebirr', 'mpesa'],
    buttonColor: AppColors.primaryBrown,
    onPaymentFinished: (message, reference, amount) {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) navigator.pop();
      onFinished();
    },
  );
}
