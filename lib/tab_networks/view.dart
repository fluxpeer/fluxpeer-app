// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common/design/tokens.dart';
import '../join/join_page.dart';
import '../settings/settings_page.dart';
import '../state/app_controller.dart';
import '../widgets/rf_kit.dart';

class NetworksTab extends StatelessWidget {
  const NetworksTab({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<AppController>();
    return Scaffold(
      appBar: AppBar(
        title: Text('net.title'.tr),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'net.join'.tr,
            onPressed: () => Get.to(() => const JoinPage()),
          ),
        ],
      ),
      body: Obx(() {
        if (c.networks.isEmpty) {
          return RfEmptyState(
            icon: Icons.qr_code_scanner,
            title: 'net.title'.tr,
            body: 'net.empty'.tr,
            action: FilledButton.icon(
              onPressed: () => Get.to(() => const JoinPage()),
              icon: const Icon(Icons.add),
              label: Text('net.join'.tr),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(FxSpace.x4),
          itemCount: c.networks.length,
          separatorBuilder: (_, _) => const SizedBox(height: FxSpace.x2),
          itemBuilder: (_, i) {
            final n = c.networks[i];
            final active = n.key == c.activeId.value;
            return Card(
              child: ListTile(
                leading: RfIconTile(
                  icon: Icons.hub_outlined,
                  active: active,
                ),
                title: Text(n.name, style: FxText.body),
                subtitle: n.needsRejoin
                    ? Text(
                        'net.rejoinRequired'.tr,
                        style: FxText.caption.copyWith(color: Fx.warning),
                      )
                    : LtrCode(
                        n.overlayV4 ?? n.controlUrl,
                        style: FxText.monoMuted,
                      ),
                trailing: PopupMenuButton<String>(
                  color: Fx.bgOverlay,
                  tooltip: 'settings.title'.tr,
                  onSelected: (v) async {
                    if (v == 'settings') {
                      Get.to(() => SettingsPage(n));
                    } else if (v == 'rename') {
                      _renameDialog(context, c, n.key, n.name);
                    } else if (v == 'leave') {
                      _confirmLeaveDialog(context, c, n.key, n.name);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'settings',
                      child: Text('settings.title'.tr,
                          style: TextStyle(color: Fx.fgPrimary)),
                    ),
                    PopupMenuItem(
                      value: 'rename',
                      child: Text('net.rename'.tr,
                          style: TextStyle(color: Fx.fgPrimary)),
                    ),
                    PopupMenuItem(
                      value: 'leave',
                      child: Text('net.leave'.tr,
                          style: TextStyle(color: Fx.danger)),
                    ),
                  ],
                ),
                onTap: () => c.switchTo(n.key),
              ),
            );
          },
        );
      }),
    );
  }

  void _confirmLeaveDialog(
      BuildContext context, AppController c, String id, String name) {
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Fx.bgOverlay,
        title: Text('net.leaveConfirmTitle'.tr, style: FxText.heading),
        content: Text('net.leaveConfirmBody'.trArgs([name]), style: FxText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: Text('common.cancel'.tr),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dctx);
              try {
                await c.leave(id);
              } catch (error) {
                Get.snackbar(
                  '',
                  'net.leaveFailed'.trArgs(['$error']),
                  titleText: const SizedBox.shrink(),
                  colorText: Fx.fgPrimary,
                  backgroundColor: Fx.bgElevated,
                );
              }
            },
            child: Text('net.leave'.tr, style: TextStyle(color: Fx.danger)),
          ),
        ],
      ),
    );
  }

  void _renameDialog(
      BuildContext context, AppController c, String id, String current) {
    final ctrl = TextEditingController(text: current);
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: Fx.bgOverlay,
        title: Text('net.rename'.tr, style: FxText.heading),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: FxText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              c.rename(id, ctrl.text);
              Navigator.pop(dctx);
            },
            child: Text('net.rename'.tr),
          ),
        ],
      ),
    );
  }
}
