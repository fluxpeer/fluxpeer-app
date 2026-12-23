// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../channel/fluxpeer_channel.dart';
import '../common/design/tokens.dart';
import '../common/privacy_consent.dart';
import '../join/join_page.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import '../status/status_page.dart';
import '../widgets/connect_ring.dart';
import '../widgets/network_switcher.dart';
import '../widgets/rf_kit.dart';

String statusLabel(FxConnState s) => switch (s) {
      FxConnState.disconnected => 'connect.tapToConnect'.tr,
      FxConnState.authorizing => 'connect.authorizing'.tr,
      FxConnState.connecting => 'connect.connecting'.tr,
      FxConnState.connected => 'connect.connected'.tr,
      FxConnState.disconnecting => 'connect.disconnecting'.tr,
      FxConnState.error => 'connect.error'.tr,
    };

String _duration(int? ms) {
  if (ms == null) return '';
  final s = (DateTime.now().millisecondsSinceEpoch - ms) ~/ 1000;
  if (s < 0) return '';
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  return h > 0
      ? '${h}h ${m}m ${sec}s'
      : '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
}

class ConnectTab extends StatefulWidget {
  const ConnectTab({super.key});

  @override
  State<ConnectTab> createState() => _ConnectTabState();
}

class _ConnectTabState extends State<ConnectTab> {
  final AppController c = Get.find<AppController>();
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && c.conn.value == FxConnState.connected) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final net = c.active;
      if (net == null) return _empty(context);
      final s = c.conn.value;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: FxSpace.x4, vertical: FxSpace.x4),
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(FxRadius.md),
                onTap: () => showNetworkSwitcher(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: FxSpace.x3, vertical: FxSpace.x2),
                  decoration: BoxDecoration(
                    color: Fx.bgSurfaceSubtle,
                    borderRadius: BorderRadius.circular(FxRadius.md),
                    border: Border.all(
                        color: Fx.border, width: FxRadius.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(net.name, style: FxText.heading),
                      const SizedBox(width: FxSpace.x1),
                      Icon(Icons.expand_more, size: 20, color: Fx.fgSecondary),
                    ],
                  ),
                ),
              ),
              const _KeepAliveHint(),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConnectRing(
                        state: s,
                        onTap: () async {
                          if (!c.isOn) {
                            final ok = await ensureVpnDisclosureAccepted(
                              context,
                              controller: c,
                            );
                            if (!ok) return;
                          }
                          await c.toggle();
                        },
                      ),
                      const SizedBox(height: FxSpace.x6),
                      Text(statusLabel(s), style: FxText.heading),
                      if (s != FxConnState.connected &&
                          (c.lastControlError.value?.isNotEmpty ?? false)) ...[
                        const SizedBox(height: FxSpace.x2),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: Text(
                            c.lastControlError.value!,
                            textAlign: TextAlign.center,
                            style: FxText.caption.copyWith(
                              color: s == FxConnState.error
                                  ? Fx.danger
                                  : Fx.warning,
                            ),
                          ),
                        ),
                      ],
                      if (s == FxConnState.connected) ...[
                        const SizedBox(height: FxSpace.x2),
                        if (c.overlay.value != null)
                          LtrCode(c.overlay.value!, style: FxText.monoMuted),
                        const SizedBox(height: 2),
                        LtrCode(_duration(c.connectedAtMs.value),
                            style: FxText.caption),
                      ],
                    ],
                  ),
                ),
              ),
              if (s == FxConnState.connected) _peerStrip(context),
              const SizedBox(height: FxSpace.x2),
            ],
          ),
        ),
      );
    });
  }

  Widget _peerStrip(BuildContext context) {
    final direct = c.peers
        .where((p) =>
            p.transport == FxTransport.udpDirect ||
            p.transport == FxTransport.tcpDirect)
        .length;
    final relay =
        c.peers.where((p) => p.transport == FxTransport.relay).length;
    return InkWell(
      borderRadius: BorderRadius.circular(FxRadius.md),
      onTap: () => Get.to(() => const StatusPage()),
      child: Container(
        padding: const EdgeInsets.all(FxSpace.x4),
        decoration: BoxDecoration(
          color: Fx.bgSurface,
          borderRadius: BorderRadius.circular(FxRadius.md),
          border: Border.all(color: Fx.border, width: FxRadius.hairline),
        ),
        child: Row(
          children: [
            const RfIconTile(icon: Icons.hub_outlined, active: true),
            const SizedBox(width: FxSpace.x3),
            Text('${c.peers.length} ${'connect.peers'.tr}', style: FxText.body),
            const SizedBox(width: FxSpace.x2),
            if (direct > 0) ...[
              RfStatusChip(
                label: '$direct',
                icon: Icons.bolt,
                tone: RfChipTone.success,
              ),
              const SizedBox(width: FxSpace.x1),
            ],
            if (relay > 0)
              RfStatusChip(
                label: '$relay',
                icon: Icons.swap_horiz,
                tone: RfChipTone.warning,
              ),
            const Spacer(),
            Icon(Icons.chevron_right, color: Fx.fgMuted),
          ],
        ),
      ),
    );
  }

  Widget _empty(BuildContext context) {
    return RfEmptyState(
      icon: Icons.hub_outlined,
      title: 'connect.noNetwork'.tr,
      action: FilledButton.icon(
        onPressed: () => Get.to(() => const JoinPage()),
        icon: const Icon(Icons.add),
        label: Text('connect.scanToJoin'.tr),
      ),
    );
  }
}

/// First-connect guidance banner (RF `KitTipBar` style): nudges the user to
/// grant keep-alive permissions so the tunnel survives screen-off / background.
class _KeepAliveHint extends StatefulWidget {
  const _KeepAliveHint();

  @override
  State<_KeepAliveHint> createState() => _KeepAliveHintState();
}

class _KeepAliveHintState extends State<_KeepAliveHint>
    with WidgetsBindingObserver {
  static bool _dismissed = false;
  bool _needed = false;
  bool _batteryExemptionSupported = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  Future<void> _reload() async {
    final s = await FluxpeerChannel.permissionStatus();
    final batterySupported = s['batteryExemptionSupported'] != false;
    final missing = s['vpn'] == false ||
        (Platform.isAndroid && batterySupported && s['battery'] == false);
    if (mounted) {
      setState(() {
        _batteryExemptionSupported = batterySupported;
        _needed = missing;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed || !_needed) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: FxSpace.x3),
      padding: const EdgeInsets.all(FxSpace.x3),
      decoration: BoxDecoration(
        color: Fx.bgSurfaceSubtle,
        borderRadius: BorderRadius.circular(FxRadius.md),
        border: Border.all(color: Fx.border, width: FxRadius.hairline),
      ),
      child: Row(
        children: [
          const RfIconTile(icon: Icons.shield_moon_outlined),
          const SizedBox(width: FxSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'perm.cardTitle'.tr,
                  style: FxText.body.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text('perm.cardBody'.tr, style: FxText.caption),
              ],
            ),
          ),
          const SizedBox(width: FxSpace.x2),
          Column(
            children: [
              TextButton(
                onPressed: () async {
                  final ok = await ensureVpnDisclosureAccepted(
                    context,
                    controller: Get.find<AppController>(),
                  );
                  if (!ok) return;
                  if (Platform.isAndroid && _batteryExemptionSupported) {
                    await FluxpeerChannel.requestBatteryExemption();
                  }
                  await FluxpeerChannel.requestVpn();
                  _reload();
                },
                child: Text('perm.cardCta'.tr),
              ),
              GestureDetector(
                onTap: () => setState(() => _dismissed = true),
                child: Text('perm.later'.tr, style: FxText.caption),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
