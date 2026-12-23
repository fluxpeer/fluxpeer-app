// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common/design/tokens.dart';
import '../common/legal_links.dart';
import '../state/app_controller.dart';
import '../widgets/rf_kit.dart';

/// Privacy Policy, Terms of Use, Support, and on-device data deletion controls.
class PrivacyLegalPage extends StatelessWidget {
  const PrivacyLegalPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<AppController>();
    return Scaffold(
      appBar: AppBar(title: Text('me.privacyLegal'.tr)),
      body: ListView(
        padding: const EdgeInsets.all(FxSpace.x4),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(FxSpace.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const RfIconTile(icon: Icons.verified_user_outlined, active: true),
                      const SizedBox(width: FxSpace.x3),
                      Expanded(
                        child: Text('privacy.summaryTitle'.tr, style: FxText.heading),
                      ),
                    ],
                  ),
                  const SizedBox(height: FxSpace.x3),
                  Text('privacy.summaryBody'.tr, style: FxText.caption),
                ],
              ),
            ),
          ),
          const SizedBox(height: FxSpace.x4),
          Card(
            child: Column(
              children: [
                _linkRow(
                  Icons.privacy_tip_outlined,
                  'privacy.policy'.tr,
                  LegalLinks.privacyPolicy,
                ),
                Divider(height: 1, color: Fx.border),
                _linkRow(
                  Icons.description_outlined,
                  'privacy.terms'.tr,
                  LegalLinks.termsOfUse,
                ),
                Divider(height: 1, color: Fx.border),
                _linkRow(
                  Icons.delete_sweep_outlined,
                  'privacy.deletionGuide'.tr,
                  LegalLinks.dataDeletion,
                ),
                Divider(height: 1, color: Fx.border),
                _linkRow(
                  Icons.help_outline,
                  'privacy.support'.tr,
                  LegalLinks.support,
                ),
              ],
            ),
          ),
          const SizedBox(height: FxSpace.x4),
          Card(
            child: ListTile(
              leading: Icon(Icons.delete_forever_outlined, color: Fx.danger),
              title: Text(
                'privacy.clearData'.tr,
                style: FxText.body.copyWith(color: Fx.danger),
              ),
              subtitle: Text('privacy.clearDataDesc'.tr, style: FxText.caption),
              onTap: () => _confirmClearAll(context, c),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linkRow(IconData icon, String title, String url) {
    return ListTile(
      leading: RfIconTile(icon: icon),
      title: Text(title, style: FxText.body),
      subtitle: LtrCode(url, style: FxText.caption),
      trailing: Icon(Icons.open_in_new, size: 18, color: Fx.fgMuted),
      onTap: () => LegalLinks.open(url),
    );
  }

  Future<void> _confirmClearAll(BuildContext context, AppController c) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Fx.bgOverlay,
        title: Text('privacy.clearDataConfirmTitle'.tr, style: FxText.heading),
        content: Text('privacy.clearDataConfirmBody'.tr, style: FxText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dctx).pop(false),
            child: Text('common.cancel'.tr),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Fx.danger,
              foregroundColor: Fx.onDanger,
            ),
            onPressed: () => Navigator.of(dctx).pop(true),
            child: Text('privacy.clearData'.tr),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await c.clearAllLocalData();
      if (Get.overlayContext != null) {
        Get.snackbar(
          'fluxpeer',
          'privacy.clearDataDone'.tr,
          colorText: Fx.fgPrimary,
          backgroundColor: Fx.bgOverlay,
        );
      }
    } catch (error) {
      if (Get.overlayContext != null) {
        Get.snackbar(
          'fluxpeer',
          'privacy.clearDataFailed'.trArgs(['$error']),
          colorText: Fx.fgPrimary,
          backgroundColor: Fx.bgOverlay,
        );
      }
    }
  }
}
