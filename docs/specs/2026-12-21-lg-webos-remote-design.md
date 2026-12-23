# PulseRemote — LG webOS Standalone Remote Design Spec

Date: 2026-12-21  
Package: `pulse_remote` (Android `applicationId` / iOS bundle ID: `com.pulseremote.app`)  
Stack: Flutter (`>=3.22.0`), Dart (`>=3.3.0 <4.0.0`), `provider` (`ChangeNotifier`), zero codegen, pure `dart:io` networking.

## 1. Goals & Constraints
- **100% standalone phone app**: talks directly to LG webOS TVs over the local Wi-Fi network. No PC bridge, no cloud relay, no IR blaster required.
- **Broad compatibility**: supports modern webOS TVs (`wss://<tv-ip>:3001`) and older webOS TVs (`ws://<tv-ip>:3000`).
- **Offline-verifiable Demo Mode**: full simulated 32" LG webOS TV (`DemoTvClient`) so users and tests can explore every screen without hardware.
- **Flagship OLED UI**: true-black `#05070A` aesthetic with crisp borders, customizable accent presets (cyan, emerald, amber, violet), accessible semantics, and ≥48dp thumb targets.

## 2. Architecture
```text
UI Layer (lib/ui/**)
  ├─ OnboardingScreen, PinLockOverlay
  ├─ 4-tab shell: RemoteScreen | TouchpadScreen | AppsInputsScreen | ExtrasScreen
  ├─ SettingsDevicesScreen
  └─ Sheets: Keyboard, Toast, Macro Editor
         │
         ▼
State Layer (lib/state/remote_controller.dart)
  ├─ RemoteController (ChangeNotifier)
  ├─ Default macros & sleep timer countdown
  ├─ Auto-reconnect with capped exponential backoff
  └─ Platform bridges (lib/platform/hardware_volume_bridge.dart, haptics_service.dart)
         │
         ▼
Protocol & Storage Core (lib/core/**)
  ├─ Models (tv_models.dart) & WebOS constants/manifest/buttons
  ├─ SsapClient (wss://:3001 -> ws://:3000 fallback) + PointerSocket
  ├─ SsdpDiscovery (UDP 239.255.255.250:1900) + WakeOnLan (magic packet)
  ├─ DemoTvClient (simulated TV state & commands)
  └─ SecureTvStorage (shared_preferences + flutter_secure_storage) + PinHasher
```

### Platform Bridges
- **Android (`MainActivity.kt`)**: Kotlin `FlutterActivity` exposing `MethodChannel("com.pulseremote.app/hardware_volume")`. Supports `setEnabled(Boolean)` and intercepts `KEYCODE_VOLUME_UP` / `KEYCODE_VOLUME_DOWN` in `dispatchKeyEvent` to emit `"volumeUp"` / `"volumeDown"` to Dart while consuming the native media-volume event.
- **iOS (`AppDelegate.swift`)**: Standard Flutter v2 lifecycle host with `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_webos._tcp`, `_ssdp._udp`), and `NSAppTransportSecurity.NSAllowsLocalNetworking = true`. Hardware volume button interception is intentionally disabled on iOS because public iOS APIs do not allow silent interception.

## 3. SSAP & Security Model
- **Transport**: prefers TLS on `wss://<tv-ip>:3001`; falls back to cleartext `ws://<tv-ip>:3000` for older webOS firmware that does not expose TLS.
- **No global TLS bypass**: `SsapClient` creates a per-`HttpClient` `badCertificateCallback` scoped strictly to `host == device.ip && port == device.port`. On first connection (TOFU), the server certificate's SHA-256 fingerprint is stored in `flutter_secure_storage` and verified on subsequent connections.
- **Platform cleartext policies**:
  - Android `network_security_config.xml` sets `<base-config cleartextTrafficPermitted="true">` because Android XML does not support private CIDR ranges (e.g. `192.168.0.0/16`). PulseRemote has zero remote cloud endpoints; cleartext is solely for legacy LAN TVs on port `3000`.
  - iOS `Info.plist` uses `NSAllowsLocalNetworking = true` so non-local connections remain ATS-protected.
- **Secret handling**: LG `client-key` pairing tokens and pinned certificate SHA-256 fingerprints are stored only in `flutter_secure_storage` (Android Keystore / iOS Keychain) and are never logged. `android:allowBackup="false"` prevents partial Keystore mismatches on restore.
- **Optional App PIN**: 4-digit PIN hashed with random salt + SHA-256 (`"$salt:$hex"`) via `PinHasher`, verified using constant-time comparison.

## 4. Feature Scope
- **Discovery & Pairing**: SSDP multicast discovery, manual IP entry, optional MAC address, TLS toggle, multi-TV switching, rename, and removal.
- **Primary Remote**: Power/Wake-on-LAN, Screen-Off (audio-only mode), Input switcher, sculpted D-pad with hold-to-repeat, Back/Home/Q.Menu/Exit, Volume & Channel rockers with live slider & mute, media transport controls, LG color keys (Red/Green/Yellow/Blue), collapsible 0–9 numpad.
- **Magic Touchpad**: full-bleed trackpad scaled by sensitivity (`0.5×–3.0×`), single-finger move/tap, two-finger or edge-rail scroll, quick navigation dock.
- **Apps, Inputs, Channels & Audio**: searchable app/channel lists, pinned favorite apps, HDMI/AV inputs with connection indicators, live channel list, sound output picker (TV Speaker, Optical, HDMI ARC, Bluetooth, Headphone, Line Out).
- **Extras & Automation**: multi-step custom macros (`launchApp`, `switchInput`, `setVolume`, `setMute`, `sendButton`, `screenOff`, `toast`, `delayMs`), Sleep Timer countdown, on-screen TV toast messages, live phone-to-TV keyboard IME input.
- **Controls & Personalization**: Android hardware volume mapping, haptic feedback toggle, auto-reconnect toggle, 4 accent themes, Demo Mode toggle.

## 5. Error Handling & Resilience
- Strict timeouts on SSAP registration and commands with user-readable status messages (`disconnected`, `discovering`, `connecting`, `awaitingPairing`, `connected`, `sleeping`, `error`).
- Missing or invalid MAC address on Wake-on-LAN surfaces an actionable message pointing the user to Device Settings.
- Auto-reconnect uses capped exponential backoff with jitter and cancels cleanly on manual disconnect or controller disposal.
- `HardwareVolumeBridge` and `HapticsService` fail soft / no-op on unsupported platforms and in headless tests.
- All timers, streams, and sockets are cancelled/closed on `dispose()`.

## 6. Testing & CI Strategy
- **Unit tests (`test/core/**`)**: model JSON round-trips, `PinHasher`, `WakeOnLan`, `SsdpDiscovery.parseResponses`, pointer frame formatting, button mappings, and `DemoTvClient`.
- **Controller tests (`test/state/**`)**: init/onboarding, Demo Mode, multi-TV CRUD, volume clamping, favorites, macro execution, sleep timer, PIN lock/unlock, error banners, and hardware volume bridge.
- **Widget tests (`test/ui/**`)**: Remote, Touchpad, Onboarding, Apps & Inputs, Extras, Settings, Keyboard sheet, and PIN lock overlay against `DemoTvClient`.
- **CI (`.github/workflows/build.yml`)**: runs `flutter pub get`, `flutter analyze`, `flutter test`, builds sideloadable Android release APK (`ubuntu-latest`), and builds unsigned iOS `Runner.app` + `PulseRemote-unsigned.ipa` (`macos-latest`).
