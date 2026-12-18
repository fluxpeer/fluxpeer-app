// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common/design/tokens.dart';
import '../join/join_page.dart';
import '../state/app_controller.dart';
import 'rf_kit.dart';

/// RF Mobile bottom-sheet network switcher (`KitSheet`: 12dp top radius, grabber).
Future<void> showNetworkSwitcher(BuildContext context) {
  final c = Get.find<AppController>();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Fx.bgOverlay,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(FxRadius.lg)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Obx(
        () => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const RfSheetGrabber(),
            ...c.networks.map(
              (n) {
                final isSelected = n.key == c.activeId.value;
                return ListTile(
                  leading: RfIconTile(
                    icon: Icons.hub_outlined,
                    active: isSelected,
                  ),
                  title: Text(n.name, style: FxText.body),
                  subtitle: n.overlayV4 != null
                      ? LtrCode(n.overlayV4!, style: FxText.monoMuted)
                      : null,
                  trailing: isSelected
                      ? Icon(Icons.check, color: Fx.brand)
                      : null,
                  onTap: () {
                    c.switchTo(n.key);
                    Navigator.pop(sheetCtx);
                  },
                );
              },
            ),
            Divider(height: 1, color: Fx.border),
            ListTile(
              leading: RfIconTile(icon: Icons.add, color: Fx.brand),
              title: Text(
                'net.join'.tr,
                style: FxText.body.copyWith(fontWeight: FontWeight.w600),
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                Get.to(() => const JoinPage());
              },
            ),
            const SizedBox(height: FxSpace.x4),
          ],
        ),
      ),
    ),
  );
}
