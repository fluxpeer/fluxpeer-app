// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluxpeer/common/i18n.dart';
import 'package:fluxpeer/common/legal_links.dart';
import 'package:fluxpeer/common/privacy_consent.dart';
import 'package:fluxpeer/common/update_service.dart';
import 'package:fluxpeer/models/models.dart';
import 'package:fluxpeer/state/app_controller.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  const fluxChannel = MethodChannel('dev.fluxpeer.app/flux');
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory tempDir;
  late GetStorage box;
  final calls = <String>[];

  setUp(() async {
    calls.clear();
    UpdateService.setNativeStoreBuild(false);
    tempDir = await Directory.systemTemp.createTemp('fluxpeer_compliance_');
    messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
      return tempDir.path;
    });
    box = GetStorage(tempDir.path.split('/').last, tempDir.path);
    await box.initStorage;
    messenger.setMockMethodCallHandler(fluxChannel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'getCurrentState':
          return {'state': 'disconnected', 'peers': <dynamic>[]};
        case 'permissionStatus':
          return {
            'vpn': false,
            'battery': false,
            'notifications': false,
            'autostart': null,
            'isStoreBuild': false,
            'batteryExemptionSupported': true,
          };
        case 'leave':
        case 'stop':
        case 'start':
          return null;
        case 'openUrl':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() async {
    UpdateService.setNativeStoreBuild(false);
    Get.reset();
    messenger.setMockMethodCallHandler(fluxChannel, null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
    messenger.setMockMethodCallHandler(pathProviderChannel, null);
  });

  testWidgets(
    'VPN disclosure blocks when declined and persists when accepted',
    (tester) async {
      final controller = AppController(storage: box);
      expect(controller.hasAcceptedVpnDisclosure, isFalse);

      bool? lastResult;
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppMessages(),
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  lastResult = await ensureVpnDisclosureAccepted(
                    context,
                    controller: controller,
                  );
                },
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      );

      // Negative control: tapping Decline must reject and keep flag false.
      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      expect(find.text('VPN Service Disclosure'), findsOneWidget);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(lastResult, isFalse);
      expect(controller.hasAcceptedVpnDisclosure, isFalse);
      expect(calls, isNot(contains('start')));

      // Positive path: tapping I Agree & Continue persists consent.
      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I Agree & Continue'));
      await tester.pumpAndSettle();
      expect(lastResult, isTrue);
      expect(controller.hasAcceptedVpnDisclosure, isTrue);

      // Subsequent invocation resolves without showing the dialog again.
      lastResult = null;
      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      expect(find.text('VPN Service Disclosure'), findsNothing);
      expect(lastResult, isTrue);
    },
  );

  test('clearAllLocalData leaves networks and resets local consent', () async {
    final controller = AppController(storage: box);
    controller.networks.add(
      const FxNetwork(
        id: 'net-1',
        name: 'Office',
        controlUrl: 'https://ctrl.example',
      ),
    );
    controller.activeId.value = controller.networks.first.key;
    controller.acceptVpnDisclosure();
    expect(controller.hasAcceptedVpnDisclosure, isTrue);

    await controller.clearAllLocalData();

    expect(calls, contains('leave'));
    expect(controller.networks, isEmpty);
    expect(controller.activeId.value, isNull);
    expect(controller.hasAcceptedVpnDisclosure, isFalse);
  });

  test('store build flag disables external self-update checks', () async {
    UpdateService.setNativeStoreBuild(true);
    expect(UpdateService.effectiveStoreBuild, isTrue);
    expect(await UpdateService.check(), isNull);
  });

  test('store compliance static artifacts and non-hash legal URLs exist', () {
    for (final url in const [
      LegalLinks.privacyPolicy,
      LegalLinks.termsOfUse,
      LegalLinks.dataDeletion,
      LegalLinks.support,
    ]) {
      expect(url, startsWith('https://fluxpeer.org/'));
      expect(url, isNot(contains('#')));
    }

    for (final font in const [
      'assets/google_fonts/HankenGrotesk-Regular.ttf',
      'assets/google_fonts/HankenGrotesk-Medium.ttf',
      'assets/google_fonts/HankenGrotesk-SemiBold.ttf',
      'assets/google_fonts/HankenGrotesk-Bold.ttf',
      'assets/google_fonts/JetBrainsMono-Regular.ttf',
    ]) {
      expect(File(font).existsSync(), isTrue, reason: 'missing $font');
    }

    for (final manifest in const [
      'ios/Runner/PrivacyInfo.xcprivacy',
      'ios/PacketTunnel/PrivacyInfo.xcprivacy',
    ]) {
      final text = File(manifest).readAsStringSync();
      expect(text, contains('NSPrivacyTracking'));
      expect(text, contains('NSPrivacyAccessedAPICategoryUserDefaults'));
      expect(text, contains('CA92.1'));
      expect(text, contains('1C8F.1'));
    }

    final iosPlist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(iosPlist, contains('ITSAppUsesNonExemptEncryption'));
    expect(iosPlist, contains('NSLocalNetworkUsageDescription'));

    final mainManifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      mainManifest,
      isNot(contains('REQUEST_IGNORE_BATTERY_OPTIMIZATIONS')),
    );

    final directManifest =
        File('android/app/src/direct/AndroidManifest.xml').readAsStringSync();
    expect(directManifest, contains('REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'));

    final playHelper = File(
      'android/app/src/play/kotlin/dev/fluxpeer/fluxpeer/BatteryExemptionHelper.kt',
    ).readAsStringSync();
    expect(
      playHelper,
      isNot(contains('REQUEST_IGNORE_BATTERY_OPTIMIZATIONS')),
    );
  });
}
