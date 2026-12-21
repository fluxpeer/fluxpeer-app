// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../common/design/tokens.dart';
import '../common/format.dart';
import '../models/models.dart';
import '../state/app_controller.dart';
import '../widgets/rf_kit.dart';

/// Status / monitor: interface card + peers list (wg-show style, mobile-friendly).
class StatusPage extends StatelessWidget {
  const StatusPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<AppController>();
    return Scaffold(
      appBar: AppBar(title: Text('status.title'.tr)),
      body: Obx(() {
        final net = c.active;
        final totalRx = c.peers.fold<int>(0, (a, p) => a + p.rxBytes);
        final totalTx = c.peers.fold<int>(0, (a, p) => a + p.txBytes);
        return RefreshIndicator(
          onRefresh: c.refreshStatus,
          color: Fx.brand,
          backgroundColor: Fx.bgSurface,
          child: ListView(
            padding: const EdgeInsets.all(FxSpace.x4),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(FxSpace.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('status.interface'.tr, style: FxText.label),
                      const SizedBox(height: FxSpace.x3),
                      _row('status.overlay'.tr, c.overlay.value ?? '—',
                          mono: true),
                      if (net?.pubkey != null)
                        _row('pubkey', shortKey(net!.pubkey!), mono: true),
                      _row('status.uptime'.tr, _uptime(c.connectedAtMs.value),
                          mono: true),
                      _row('status.transfer'.tr,
                          '↓${fmtBytes(totalRx)}  ↑${fmtBytes(totalTx)}',
                          mono: true),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: FxSpace.x4),
              Text('${c.peers.length} ${'connect.peers'.tr}',
                  style: FxText.label),
              const SizedBox(height: FxSpace.x2),
              if (c.peers.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(FxSpace.x6),
                  child: Center(child: Text('—', style: FxText.caption)),
                ),
              ...c.peers.map(_peerTile),
            ],
          ),
        );
      }),
    );
  }

  String _uptime(int? ms) {
    if (ms == null) return '—';
    final s = (DateTime.now().millisecondsSinceEpoch - ms) ~/ 1000;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m ${s % 60}s';
  }

  Widget _row(String k, String v, {bool mono = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: FxText.caption),
            Flexible(
              child: mono
                  ? LtrCode(v, textAlign: TextAlign.end, style: FxText.mono)
                  : Text(v, textAlign: TextAlign.end, style: FxText.body),
            ),
          ],
        ),
      );

  (String, IconData, RfChipTone) _transportBadge(FxTransport transport) {
    switch (transport) {
      case FxTransport.udpDirect:
        return ('status.transport.udpDirect'.tr, Icons.bolt, RfChipTone.success);
      case FxTransport.tcpDirect:
        return ('status.transport.tcpDirect'.tr, Icons.cable, RfChipTone.success);
      case FxTransport.relay:
        return ('status.transport.relay'.tr, Icons.swap_horiz, RfChipTone.warning);
      case FxTransport.connecting:
        return ('status.transport.connecting'.tr, Icons.sync, RfChipTone.neutral);
      case FxTransport.idle:
        return ('status.transport.idle'.tr, Icons.pause_circle_outline, RfChipTone.neutral);
      case FxTransport.unknown:
        return ('status.transport.unknown'.tr, Icons.help_outline, RfChipTone.neutral);
    }
  }

  Widget _peerTile(FxPeer p) {
    final (label, icon, tone) = _transportBadge(p.transport);
    final sec = p.security;
    final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final freshness = sec?.freshnessAt(nowUnix);
    return Card(
      margin: const EdgeInsets.only(bottom: FxSpace.x2),
      child: Padding(
        padding: const EdgeInsets.all(FxSpace.x3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    p.name,
                    style: FxText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                RfStatusChip(
                  label: label,
                  icon: icon,
                  tone: tone,
                ),
                const SizedBox(width: FxSpace.x2),
                LtrCode(
                  p.rttMs != null ? '${p.rttMs}ms' : '—',
                  style: FxText.caption,
                ),
              ],
            ),
            if (sec != null) ...[
              const SizedBox(height: FxSpace.x2),
              Wrap(
                spacing: FxSpace.x1,
                runSpacing: FxSpace.x1,
                children: [
                  RfStatusChip(
                    label: 'peer:${sec.peerState}',
                    tone: sec.peerState == 'hybrid-active'
                        ? RfChipTone.success
                        : sec.peerState == 'blocked'
                            ? RfChipTone.danger
                            : RfChipTone.neutral,
                  ),
                  if (sec.relayLinkState != null)
                    RfStatusChip(
                      label: 'relay:${sec.relayLinkState}',
                      tone: sec.relayLinkState == 'hybrid-active'
                          ? RfChipTone.success
                          : RfChipTone.neutral,
                    ),
                  if (freshness != null)
                    RfStatusChip(
                      label: freshness,
                      tone: freshness == 'fresh'
                          ? RfChipTone.success
                          : freshness == 'stale'
                              ? RfChipTone.warning
                              : RfChipTone.neutral,
                    ),
                ],
              ),
            ],
            const SizedBox(height: FxSpace.x2),
            Row(
              children: [
                LtrCode(p.endpoint ?? '—', style: FxText.monoMuted),
                const Spacer(),
                Text(agoMs(p.lastHandshakeMs), style: FxText.caption),
              ],
            ),
            const SizedBox(height: 2),
            LtrCode(
              '↓${fmtBytes(p.rxBytes)}  ↑${fmtBytes(p.txBytes)}',
              style: FxText.caption,
            ),
          ],
        ),
      ),
    );
  }
}
