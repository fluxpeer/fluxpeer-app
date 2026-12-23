// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../state/app_controller.dart';
import 'design/tokens.dart';
import 'legal_links.dart';

/// Prominent in-app VPN service disclosure required before invoking Android
/// `VpnService.prepare()` or establishing the first iOS/Android VPN tunnel.
///
/// Returns `true` if the user has already consented or explicitly taps
/// "I Agree & Continue", and `false` if they decline.
Future<bool> ensureVpnDisclosureAccepted(
  BuildContext context, {
  required AppController controller,
}) async {
  if (controller.hasAcceptedVpnDisclosure) return true;
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dctx) => AlertDialog(
      backgroundColor: Fx.bgOverlay,
      title: Row(
        children: [
          Icon(Icons.shield_outlined, color: Fx.brand, size: 22),
          const SizedBox(width: FxSpace.x2),
          Expanded(
            child: Text('privacy.vpnDialogTitle'.tr, style: FxText.heading),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('privacy.vpnDialogBody'.tr, style: FxText.body),
            const SizedBox(height: FxSpace.x3),
            Text('privacy.vpnDialogPoints'.tr, style: FxText.caption),
            const SizedBox(height: FxSpace.x3),
            TextButton.icon(
              onPressed: () => LegalLinks.open(LegalLinks.privacyPolicy),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text('privacy.viewPolicy'.tr),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dctx).pop(false),
          child: Text('privacy.decline'.tr),
        ),
        FilledButton(
          onPressed: () {
            controller.acceptVpnDisclosure();
            Navigator.of(dctx).pop(true);
          },
          child: Text('privacy.agreeContinue'.tr),
        ),
      ],
    ),
  );
  return accepted == true;
}
