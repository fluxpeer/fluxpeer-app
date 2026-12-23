// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../channel/fluxpeer_channel.dart';
import '../common/app_theme.dart';
import '../common/design/tokens.dart';
import '../common/i18n.dart';
import '../common/update_service.dart';
import '../models/models.dart';

/// Central app state: joined networks (persisted locally), the active network,
/// live tunnel connection state + peers. Bridges the platform channel and the
/// UI. Cold-start restores from storage AND syncs live state from the running
/// tunnel (the tunnel lives in the OS NE/VpnService process, not this one).
class AppController extends GetxController with WidgetsBindingObserver {
  final RxList<FxNetwork> networks = <FxNetwork>[].obs;
  final RxnString activeId = RxnString();
  final Rx<FxConnState> conn = FxConnState.disconnected.obs;
  final RxList<FxPeer> peers = <FxPeer>[].obs;
  final RxnString overlay = RxnString();
  final RxnInt connectedAtMs = RxnInt();
  final RxnString lastControlError = RxnString();
  final RxnInt retryAttempt = RxnInt();
  final RxBool isMock = false.obs;
  final Rxn<AppUpdateInfo> availableUpdate = Rxn<AppUpdateInfo>();

  AppController({GetStorage? storage}) : _box = storage ?? GetStorage();

  final GetStorage _box;
  StreamSubscription<FxStateSnapshot>? _sub;

  static const _kNetworks = 'networks';
  static const _kActive = 'activeId';
  static const _kTab = 'tab';
  static const _kTheme = 'themeMode';
  static const _kVpnDisclosureAccepted = 'vpnDisclosureAcceptedV1';

  final RxBool isStoreBuild = UpdateService.effectiveStoreBuild.obs;

  FxNetwork? get active {
    for (final n in networks) {
      if (n.key == activeId.value) return n;
    }
    return null;
  }

  bool get isBusy =>
      conn.value == FxConnState.connecting ||
      conn.value == FxConnState.authorizing;

  bool get isOn => conn.value == FxConnState.connected || isBusy;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this); // resume → re-sync from the tunnel host
    _load();
    _init();
  }

  Future<AppUpdateInfo?> checkForUpdate({bool silent = false}) async {
    if (isStoreBuild.value || UpdateService.effectiveStoreBuild) return null;
    final info = await UpdateService.check();
    availableUpdate.value = info;
    if (!silent && info == null && Get.overlayContext != null) {
      Get.snackbar('fluxpeer', 'update.upToDate'.tr,
          colorText: Fx.fgPrimary, backgroundColor: Fx.bgElevated);
    }
    return info;
  }

  bool get hasAcceptedVpnDisclosure =>
      _box.read<bool>(_kVpnDisclosureAccepted) ?? false;

  void acceptVpnDisclosure() => _box.write(_kVpnDisclosureAccepted, true);

  /// Stop any active tunnel, wipe native credentials/VPN profiles for all
  /// joined networks, and erase local app state.
  Future<void> clearAllLocalData() async {
    if (isOn) {
      await FluxpeerChannel.stopTunnel();
    }
    final snapshot = List<FxNetwork>.from(networks);
    for (final net in snapshot) {
      await FluxpeerChannel.leave(net);
    }
    networks.clear();
    activeId.value = null;
    peers.clear();
    overlay.value = null;
    connectedAtMs.value = null;
    lastControlError.value = null;
    retryAttempt.value = null;
    conn.value = FxConnState.disconnected;
    _box.remove(_kNetworks);
    _box.remove(_kActive);
    _box.remove(_kVpnDisclosureAccepted);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The tunnel runs in the VpnService/NE process independent of the UI; on
    // foreground, pull the live state so the UI reflects reality (it may have
    // connected/dropped while we were backgrounded).
    if (state == AppLifecycleState.resumed) refreshStatus();
  }

  @override
  void didChangePlatformBrightness() {
    // Follow-system theme reacts immediately to OS dark/light transitions.
    if (themeMode == 'system') {
      _applyMode('system');
      Get.changeTheme(buildFluxpeerTheme());
    }
  }

  Future<void> _init() async {
    // Cold-start sync first — primes mock detection if the native tunnel host is
    // absent — then subscribe to the live status stream.
    try { await _coldSync(); } catch (error) { _nativeError(error); return; }
    isMock.value = FluxpeerChannel.usingMock;
    _sub = FluxpeerChannel.statusStream().listen(_apply, onError: _nativeError);
    unawaited(_syncDistributionMode());
  }

  Future<void> _syncDistributionMode() async {
    try {
      final s = await FluxpeerChannel.permissionStatus();
      if (s['isStoreBuild'] == true) {
        UpdateService.setNativeStoreBuild(true);
        isStoreBuild.value = true;
      }
    } catch (_) {
      // Non-fatal: compile-time FLUXPEER_STORE_BUILD remains authoritative.
    }
  }

  void _load() {
    final raw = _box.read<List>(_kNetworks) ?? const [];
    networks.assignAll(
      raw.map((e) => FxNetwork.fromJson(Map<String, dynamic>.from(e as Map))),
    );
    final saved = _box.read<String>(_kActive);
    final matches = networks.where((n) => n.key == saved || n.id == saved).toList();
    activeId.value = matches.length == 1 ? matches.single.key : null;
    _persist();
  }

  void _persist() {
    _box.write(_kNetworks, networks.map((n) => n.toJson()).toList());
    final id = activeId.value;
    if (id != null) { _box.write(_kActive, id); } else { _box.remove(_kActive); }
  }

  Future<void> _coldSync() async {
    _apply(await FluxpeerChannel.getCurrentState());
  }

  void _nativeError(Object error) {
    conn.value = FxConnState.error;
    final raw = error.toString();
    final revoked = RegExp(r'\b(401|403|unauthorized|permission\s*denied|revoked)\b',
            caseSensitive: false)
        .hasMatch(raw);
    final message = revoked ? 'connect.revokedHint'.tr : raw;
    lastControlError.value = message;
    _lastErrorToast = message;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.overlayContext != null) {
        Get.snackbar(
          '',
          message,
          titleText: const SizedBox.shrink(),
          colorText: Fx.fgPrimary,
          backgroundColor: Fx.bgElevated,
        );
      }
    });
  }

  String? _lastWarning;
  String? _lastErrorToast;

  void _apply(FxStateSnapshot s) {
    if (s.warning != null && s.warning != _lastWarning) {
      Get.snackbar(
        '',
        s.warning!,
        titleText: const SizedBox.shrink(),
        colorText: Fx.fgPrimary,
        backgroundColor: Fx.bgElevated,
      );
    }
    _lastWarning = s.warning;
    conn.value = s.state;
    peers.assignAll(s.peers);
    overlay.value = s.overlayV4 ?? active?.overlayV4;
    connectedAtMs.value = s.connectedAtMs;
    if (s.state == FxConnState.connected) {
      lastControlError.value = null;
      retryAttempt.value = null;
      _lastErrorToast = null;
    } else {
      final err = s.lastControlError;
      if (err != null && err.isNotEmpty) {
        final revoked = RegExp(
                r'\b(401|403|unauthorized|permission\s*denied|revoked)\b',
                caseSensitive: false)
            .hasMatch(err);
        final display = revoked ? 'connect.revokedHint'.tr : err;
        lastControlError.value = display;
        if (s.state == FxConnState.error && display != _lastErrorToast) {
          _lastErrorToast = display;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (Get.overlayContext != null) {
              Get.snackbar(
                '',
                display,
                titleText: const SizedBox.shrink(),
                colorText: Fx.fgPrimary,
                backgroundColor: Fx.bgElevated,
              );
            }
          });
        }
      } else if (s.state != FxConnState.error) {
        lastControlError.value = null;
      }
      retryAttempt.value = s.retryAttempt;
    }
    if (s.networkId != null && s.state != FxConnState.disconnected) {
      final matches = networks.where((n) => n.key == s.networkId || n.id == s.networkId).toList();
      activeId.value = matches.length == 1 ? matches.single.key : null;
    }
  }

  Future<FxNetwork> joinToken(String token, String device) async {
    final net = await FluxpeerChannel.join(token, device);
    networks.removeWhere((n) => n.key == net.key);
    networks.add(net);
    // Keep activeId aligned with the running tunnel when already connected/busy
    // so tapping the newly joined network triggers switchTo() cleanly.
    if (!isOn || activeId.value == null) {
      activeId.value = net.key;
    }
    _persist();
    return net;
  }

  Future<void> toggle() async {
    final net = active;
    if (net == null) return;
    try {
      if (isOn) {
        conn.value = FxConnState.disconnecting;
        lastControlError.value = null;
        retryAttempt.value = null;
        _lastErrorToast = null;
        await FluxpeerChannel.stopTunnel();
      } else {
        if (net.needsRejoin) throw StateError('Rejoin this network before connecting');
        conn.value = FxConnState.connecting;
        lastControlError.value = null;
        retryAttempt.value = null;
        _lastErrorToast = null;
        await FluxpeerChannel.startTunnel(net);
      }
    } catch (error) { _nativeError(error); }
  }

  Future<void> switchTo(String id) async {
    if (id == activeId.value) return;
    try {
      if (isOn) await FluxpeerChannel.stopTunnel();
      activeId.value = id;
      _persist();
    } catch (error) { _nativeError(error); }
  }

  Future<void> leave(String id) async {
    final matches = networks.where((n) => n.key == id);
    if (matches.isEmpty) return;
    // Native stop + credential/config deletion must finish before UI removal.
    await FluxpeerChannel.leave(matches.first);
    networks.removeWhere((n) => n.key == id);
    if (activeId.value == id) {
      activeId.value = networks.isEmpty ? null : networks.first.key;
    }
    _persist();
  }

  void updateNetwork(FxNetwork net) {
    final i = networks.indexWhere((n) => n.key == net.key);
    if (i >= 0) networks[i] = net;
    _persist();
  }

  /// Set the active network's connection mode ('auto' | 'anytls' | 'tcp-bond').
  /// Takes effect on the next (re)connect.
  void setTransport(String proto) {
    final n = active;
    if (n != null) updateNetwork(n.copyWith(transportProtocol: proto));
  }

  void rename(String id, String name) {
    final i = networks.indexWhere((n) => n.key == id);
    if (i >= 0 && name.trim().isNotEmpty) {
      networks[i] = networks[i].copyWith(name: name.trim());
      _persist();
    }
  }

  Future<void> refreshStatus() async {
    try { await _coldSync(); } catch (error) { _nativeError(error); }
  }

  bool get usingMock => FluxpeerChannel.usingMock;

  int get lastTab => _box.read<int>(_kTab) ?? 0;
  void saveTab(int i) => _box.write(_kTab, i);

  // theme: 'system' | 'dark' | 'light'
  String get themeMode => _box.read<String>(_kTheme) ?? 'system';

  void applyThemeAtStartup() => _applyMode(themeMode);

  void setThemeMode(String m) {
    _box.write(_kTheme, m);
    _applyMode(m);
    Get.changeTheme(buildFluxpeerTheme());
  }

  // language: 'en' | 'zh_Hans' (persisted). Absent = follow the system locale.
  static const _kLang = 'lang';

  String? get savedLang => _box.read<String>(_kLang);

  /// Startup locale: an explicit saved choice wins; otherwise follow the device
  /// locale (zh → Simplified Chinese), falling back to English. Fixes the app
  /// defaulting to English on a zh-locale device.
  Locale get startupLocale => resolveAppLocale(
        savedLang,
        WidgetsBinding.instance.platformDispatcher.locale,
      );

  /// Persist + apply a language choice from the Language picker.
  void setLanguage(String code) {
    _box.write(_kLang, code);
    Get.updateLocale(
      resolveAppLocale(code, WidgetsBinding.instance.platformDispatcher.locale),
    );
  }

  void _applyMode(String m) {
    final dark = switch (m) {
      'dark' => true,
      'light' => false,
      _ => WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
    };
    Fx.applyDark(dark);
  }

  /// Export display settings; restored memberships must enroll again.
  String exportBackup() =>
      jsonEncode(networks.map((n) => n.toBackup()).toList());

  /// Import a JSON backup; returns the number of new networks added.
  int importBackup(String raw) {
    final list = jsonDecode(raw) as List;
    var added = 0;
    // Validate every record before changing UI/storage; old backups also require rejoin.
    final restored = list.map((e) {
      final n = FxNetwork.fromJson(Map<String, dynamic>.from(e as Map));
      final display = FxNetwork.fromJson(n.toBackup());
      display.key; // Validate the origin before applying any entry.
      return display;
    }).toList();
    for (final n in restored) {
      if (!networks.any((x) => x.key == n.key)) {
        networks.add(n);
        added++;
      }
    }
    if (activeId.value == null && networks.isNotEmpty) {
      activeId.value = networks.first.key;
    }
    _persist();
    return added;
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.onClose();
  }
}
