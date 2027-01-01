import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Amharic user-facing text for server/client license statuses.
String licenseStatusMessage(String status) => switch (status) {
      'bound' || 'already_bound' => 'ተሳክቷል! መተግበሪያው ተከፍቷል።',
      'paid' || 'already_paid' => 'ክፍያው ተረጋግጧል።',
      'invalid_code' => 'ኮዱ አልተገኘም። እባክዎ ያረጋግጡ።',
      'unpaid' || 'not_paid' => 'ክፍያው ገና አልተረጋገጠም። ጥቂት ቆይተው እንደገና ይሞክሩ።',
      'device_mismatch' => 'ይህ ፈቃድ በሌላ ስልክ ላይ ተመዝግቧል። ስልክ ከቀየሩ የማስተላለፍ ጥያቄ ይላኩ።',
      'revoked' => 'ይህ ፈቃድ ተሰርዟል። እባክዎ የሰንበት ትምህርት ቤቱን ቢሮ ያነጋግሩ።',
      'rate_limited' => 'ብዙ ሙከራዎች ተደርገዋል። ከአንድ ሰዓት በኋላ ይሞክሩ።',
      'network' => 'የኢንተርኔት ግንኙነት የለም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።',
      'not_configured' => 'መተግበሪያው ከአገልጋዩ ጋር አልተዋቀረም። እባክዎ አስተዳዳሪውን ያነጋግሩ።',
      'invalid_receipt' => 'የአገልጋዩ ማረጋገጫ ትክክል አይደለም። እባክዎ እንደገና ይሞክሩ።',
      'invalid_phone' => 'ትክክለኛ የስልክ ቁጥር ያስገቡ (ለምሳሌ 0911223344)።',
      'too_many_pending_orders' => 'ብዙ ያልተከፈሉ ትዕዛዞች አሉ። ነገ እንደገና ይሞክሩ።',
      'amount_mismatch' => 'የተከፈለው መጠን ትክክል አይደለም። ቢሮውን ያነጋግሩ።',
      'unknown_tx_ref' => 'ክፍያው አልተገኘም።',
      'requested' => 'ጥያቄዎ ደርሷል። አስተዳዳሪው ካጸደቀ በኋላ ኮዱን በዚህ ስልክ እንደገና ያስገቡ።',
      'already_requested' => 'ቀደም ሲል ጥያቄ ልከዋል፤ በመጠባበቅ ላይ ነው።',
      'not_needed' => 'ይህ ስልክ አስቀድሞ ተመዝግቧል፤ ኮዱን ያስገቡ።',
      'invalid_device' => 'የመሣሪያ መለያ ችግር። መተግበሪያውን ዘግተው ይክፈቱ።',
      _ => 'ስህተት ተከስቷል ($status)።',
    };

Color licenseStatusColor(String status) => switch (status) {
      'bound' || 'already_bound' || 'paid' || 'already_paid' || 'requested' => AppColors.success,
      'unpaid' || 'not_paid' || 'already_requested' || 'network' || 'not_needed' => AppColors.warning,
      _ => AppColors.danger,
    };
