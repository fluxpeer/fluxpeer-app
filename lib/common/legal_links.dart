// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../channel/fluxpeer_channel.dart';
import 'design/tokens.dart';

/// Official public legal and support URLs published by Sylvode LLC.
class LegalLinks {
  LegalLinks._();

  static const String privacyPolicy = 'https://fluxpeer.org/privacy';
  static const String termsOfUse = 'https://fluxpeer.org/terms';
  static const String dataDeletion = 'https://fluxpeer.org/account-deletion';
  static const String support = 'https://fluxpeer.org/support';

  static Future<void> open(String url) async {
    final opened = await FluxpeerChannel.openUrl(url);
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: url));
      if (Get.overlayContext != null) {
        Get.snackbar(
          'fluxpeer',
          'privacy.linkCopied'.trArgs([url]),
          colorText: Fx.fgPrimary,
          backgroundColor: Fx.bgOverlay,
        );
      }
    }
  }
}
