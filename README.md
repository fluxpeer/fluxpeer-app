# fluxpeer (mobile)

The **fluxpeer** mobile mesh-VPN client: a Flutter UI driving the fluxpeer mesh
engine through a Rust FFI. The device joins a fluxpeer mesh and runs as a
WireGuard-compatible mesh node — split-tunnel by default, never a public-exit VPN.

- **UI**: Flutter (`lib/`) — onboarding/join, connect ring, network switcher,
  status, settings, and config import.
- **Engine**: the Rust mesh client engine (`fp-node-client-sys` in the core repo),
  cross-built into native libraries and called over a platform channel
  (Android `VpnService`, iOS `NEPacketTunnelProvider`).

## Build prerequisites

The native engine is **not** built by Flutter. Build it first from the core
repository (https://github.com/fluxpeer/fluxpeer):

```bash
# in the fluxpeer core repo
scripts/build-android.sh   # produces android/app/src/main/jniLibs/<abi>/*.so
scripts/build-ios.sh       # produces the iOS PacketTunnel framework
```

Then build the app:

```bash
flutter pub get
flutter run                # debug (Android ID: org.fluxpeer.android.dev)
flutter build apk          # Android release (ID: org.fluxpeer.android; requires release keystore)
flutter build ios          # iOS release (ID: org.fluxpeer.ios; set your own signing team)
```

### Android release signing

Release builds (`flutter build apk --release`, `flutter build appbundle --release`)
fail closed if release signing credentials are missing and never fall back to the
debug keystore. Debug builds (`org.fluxpeer.android.dev`) and unit tests do not
require a release keystore.

Configure local signing by copying `android/key.properties.example` to
`android/key.properties` (gitignored):

```properties
storeFile=upload-keystore.jks
storePassword=<keystore-password>
keyAlias=<key-alias>
keyPassword=<key-password>
```

For CI or environment-based builds, set `FLUXPEER_ANDROID_KEYSTORE_PATH`,
`FLUXPEER_ANDROID_STORE_PASSWORD`, `FLUXPEER_ANDROID_KEY_ALIAS`, and
`FLUXPEER_ANDROID_KEY_PASSWORD`.

GitHub Actions release builds (`.github/workflows/release.yml`) require four
repository secrets: `FLUXPEER_ANDROID_KEYSTORE_BASE64`,
`FLUXPEER_ANDROID_STORE_PASSWORD`, `FLUXPEER_ANDROID_KEY_ALIAS`, and
`FLUXPEER_ANDROID_KEY_PASSWORD`.

### iOS signing

`DEVELOPMENT_TEAM` is intentionally empty in `ios/Runner.xcodeproj/project.pbxproj`.
Set your Apple Developer team and provision `org.fluxpeer.ios`,
`org.fluxpeer.ios.PacketTunnel`, and App Group `group.org.fluxpeer.ios` before
building for a device. See [`ios/FLUXPEER_IOS_SETUP.md`](ios/FLUXPEER_IOS_SETUP.md).

## License

AGPL-3.0-or-later. See [`LICENSE`](LICENSE) and the full text in
[`LICENSE-AGPL-3.0.txt`](LICENSE-AGPL-3.0.txt). A commercial license (to use this
client without AGPL obligations) is available: licensing@fluxpeer.org. See
[LICENSING.md](https://github.com/fluxpeer/fluxpeer/blob/main/LICENSING.md) and
[TRADEMARKS.md](https://github.com/fluxpeer/fluxpeer/blob/main/TRADEMARKS.md).

**App Store / marketplaces:** an additional permission lets this AGPL app be
distributed via the Apple App Store / Google Play despite their terms of service —
see [`LICENSE-APP-STORE-EXCEPTION.md`](LICENSE-APP-STORE-EXCEPTION.md).

## Contributing

Contributions are welcome. fluxpeer uses a **Contributor License Agreement** so the
project can ship to app stores and offer a commercial edition — see [`CLA.md`](CLA.md).
Sign off commits with `git commit -s` (DCO) and confirm CLA agreement in your PR.
