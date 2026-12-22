// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxpeer/common/i18n.dart';
import 'package:fluxpeer/models/models.dart';
import 'package:fluxpeer/state/app_controller.dart';
import 'package:fluxpeer/status/status_page.dart';
import 'package:fluxpeer/tab_connect/view.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  test(
      'transportFromName maps udp-direct, tcp-direct, relay variants, and unknown faithfully',
      () {
    expect(transportFromName('udp-direct'), FxTransport.udpDirect);
    expect(transportFromName('udpDirect'), FxTransport.udpDirect);
    expect(transportFromName('direct'), FxTransport.udpDirect);

    expect(transportFromName('tcp-direct'), FxTransport.tcpDirect);
    expect(transportFromName('tcpDirect'), FxTransport.tcpDirect);

    expect(transportFromName('relay'), FxTransport.relay);
    expect(transportFromName('relay-tcp'), FxTransport.relay);
    expect(transportFromName('relay-anytls'), FxTransport.relay);
    expect(transportFromName('relay-bond'), FxTransport.relay);

    expect(transportFromName('connecting'), FxTransport.connecting);
    expect(transportFromName('idle'), FxTransport.idle);

    // Unknown or missing transport must NEVER be misclassified as relay or direct.
    expect(transportFromName(null), FxTransport.unknown);
    expect(transportFromName(''), FxTransport.unknown);
    expect(transportFromName('mystery-carrier'), FxTransport.unknown);
  });

  test(
      'FxPeerSecurity distinguishes fresh, stale, unknown and separates peer vs relay state',
      () {
    const now = 1700000100;
    final peer = FxPeer.fromJson({
      'name': 'node-b',
      'public_key': 'aa',
      'transport': 'relay-anytls',
      'security': {
        'applied_policy_revision': '7',
        'observed_at_unix': now - 10,
        'stale_after_seconds': 45,
        'peer_confidentiality': {
          'state': 'blocked',
          'reason': 'peer_channel_unsupported',
        },
        'relay_link': {
          'state': 'hybrid-active',
          'kx_group': 'X25519MLKEM768',
        },
      },
    });
    expect(peer.transport, FxTransport.relay);
    expect(peer.security, isNotNull);
    expect(peer.security!.peerState, 'blocked');
    expect(peer.security!.peerReason, 'peer_channel_unsupported');
    expect(peer.security!.relayLinkState, 'hybrid-active');
    expect(peer.security!.relayKxGroup, 'X25519MLKEM768');
    expect(peer.security!.freshnessAt(now), 'fresh');
    expect(peer.security!.freshnessAt(now + 40), 'stale');

    final noTs = FxPeerSecurity.fromJson({
      'peer_confidentiality': {'state': 'classical'},
    });
    expect(noTs.freshnessAt(now), 'unknown');

    // Legacy peer without security object parses cleanly with null security.
    final legacy = FxPeer.fromJson({
      'name': 'old',
      'pubkey': 'bb',
      'transport': 'tcp-direct',
    });
    expect(legacy.transport, FxTransport.tcpDirect);
    expect(legacy.security, isNull);
  });

  group('StatusPage rendering', () {
    const fluxChannel = MethodChannel('dev.fluxpeer.app/flux');
    const eventChannel = MethodChannel('dev.fluxpeer.app/fluxStatus');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    late Directory dir;
    late GetStorage storage;

    setUp(() async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final nowUnix = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      dir = await Directory.systemTemp.createTemp('fluxpeer-status-test-');
      messenger.setMockMethodCallHandler(pathChannel, (_) async => dir.path);
      messenger.setMockMethodCallHandler(fluxChannel, (_) async => {
            'state': 'connected',
            'peers': [
              {'name': 'peer-tcp', 'pubkey': '11', 'transport': 'tcp-direct'},
              {'name': 'peer-unk', 'pubkey': '22', 'transport': 'mystery-link'},
              {
                'name': 'peer-rel',
                'pubkey': '33',
                'transport': 'relay-anytls',
                'security': {
                  'observed_at_unix': nowUnix - 5,
                  'stale_after_seconds': 45,
                  'peer_confidentiality': {'state': 'blocked'},
                  'relay_link': {'state': 'hybrid-active'},
                },
              },
            ],
          });
      messenger.setMockMethodCallHandler(eventChannel, (_) async => null);
      storage = GetStorage(dir.path.split('/').last, dir.path);
      await storage.initStorage;
    });

    tearDown(() async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Get.reset();
      messenger.setMockMethodCallHandler(fluxChannel, null);
      messenger.setMockMethodCallHandler(eventChannel, null);
      messenger.setMockMethodCallHandler(pathChannel, null);
      await dir.delete(recursive: true);
    });

    testWidgets(
        'StatusPage renders tcp-direct, unknown, and separate peer/relay security chips',
        (tester) async {
      Get.reset();
      final ctrl = AppController(storage: storage);
      Get.put<AppController>(ctrl);

      await tester.pumpWidget(GetMaterialApp(
        translations: AppMessages(),
        locale: const Locale('en'),
        home: const StatusPage(),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('TCP direct'), findsOneWidget);
      expect(find.text('unknown'), findsOneWidget);
      expect(find.text('peer:blocked'), findsOneWidget);
      expect(find.text('relay:hybrid-active'), findsOneWidget);
      expect(find.text('fresh'), findsOneWidget);
    });

    testWidgets(
        'ConnectTab displays failure banner on error/disconnected and hides it when clean or connected',
        (tester) async {
      Get.reset();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(fluxChannel, (_) async => {
            'state': 'disconnected',
            'peers': const <Map<String, dynamic>>[],
          });
      final ctrl = AppController(storage: storage);
      Get.put<AppController>(ctrl);

      await tester.pumpWidget(GetMaterialApp(
        translations: AppMessages(),
        locale: const Locale('en'),
        home: const Scaffold(body: ConnectTab()),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      const net = FxNetwork(
        id: 'net-1',
        name: 'qa-net',
        controlUrl: 'https://ctl.example',
        deviceId: 'dev-1',
        pubkey: 'pk-1',
      );
      ctrl.networks.add(net);
      ctrl.activeId.value = net.key;
      ctrl.conn.value = FxConnState.error;
      ctrl.lastControlError.value = 'Control server unreachable after 25s';
      await tester.pump();
      expect(find.text('Control server unreachable after 25s'), findsOneWidget);

      // Defensive: non-empty error banner stays visible even if state snaps to disconnected.
      ctrl.conn.value = FxConnState.disconnected;
      await tester.pump();
      expect(find.text('Control server unreachable after 25s'), findsOneWidget);

      // Negative control: clean user disconnect hides banner.
      ctrl.lastControlError.value = null;
      await tester.pump();
      expect(find.text('Control server unreachable after 25s'), findsNothing);

      // Negative control: connected state hides banner even if a diagnostic string were lingering.
      ctrl.lastControlError.value = 'Control server unreachable after 25s';
      ctrl.conn.value = FxConnState.connected;
      await tester.pump();
      expect(find.text('Control server unreachable after 25s'), findsNothing);

      // Dispose ConnectTab so its 1s duration ticker is cancelled cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
