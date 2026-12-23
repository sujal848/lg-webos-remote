# PulseRemote

**PulseRemote** is a sleek, true-black OLED remote control app for **LG webOS TVs**.

- **100% standalone** — runs right on your phone.
- **No PC, server, or cloud account required** — connects directly to your TV over local Wi-Fi.
- **No IR blaster required** — works over LG's built-in webOS network protocol (SSAP), including Magic-Remote touchpad, live keyboard, app launching, and on-screen messages.
- **Optional Android IR remote** — choose **Use IR remote** during setup, from the offline remote, or in **Settings & TVs**. Point a phone with a built-in 38 kHz IR blaster at the TV for basic buttons. IR requires no pairing and cannot read TV state or provide touchpad, keyboard, or app controls.

---

## Quick Feature Checklist

- [x] Auto-discover LG webOS TVs on Wi-Fi (SSDP) or add manually by IP
- [x] Supports modern (`wss://:3001` with TOFU cert pinning) & legacy (`ws://:3000`) webOS TVs
- [x] Multi-TV management (save, switch, rename, edit Wake-on-LAN MAC, remove)
- [x] Wake-on-LAN power-on when the TV is in standby
- [x] OLED remote with Power, Screen-Off (audio-only), D-pad (hold-to-repeat), Back, Home, Q.Menu, Exit, Info, Guide, Color Keys, 0–9 Numpad, Volume & Channel rockers, Media controls
- [x] Magic Touchpad with sensitivity slider (0.5×–3.0×), tap-to-click, and two-finger / edge-rail scrolling
- [x] Apps, Inputs (HDMI/AV), Live Channels & Sound Output switcher with search and pinned favorites
- [x] Custom multi-step Macros (e.g., Movie Night, Audio-Only YouTube, Quiet Night)
- [x] Sleep Timer with live countdown & automatic TV power-off
- [x] Live phone-to-TV Keyboard input & custom TV Toast messages
- [x] Hardware volume button control (Android) & haptic feedback
- [x] 4 OLED accent themes (Cyan, Emerald, Amber, Violet) & optional 4-digit PIN lock
- [x] Built-in **Demo Mode** to explore everything with zero TV needed

---

## 1. Required LG TV Settings

Before pairing, turn on these settings on your LG TV (names vary slightly by webOS year):

1. **Same Wi-Fi / LAN**: Your phone and TV must be on the same home network (not Guest Wi-Fi / AP isolation).
2. **LG Connect Apps** (required for pairing & control):
   - *Newer webOS (webOS 22/23/24)*: **Settings → General → External Devices → TV On With Mobile / Connect Apps** (also check **Settings → Support / Devices → External Devices → LG Connect Apps → On**).
   - *Older webOS (webOS 3–6)*: **Settings → Network → LG Connect Apps → On**.
3. **Mobile TV On** (required for **Wake-on-LAN** power-on from standby):
   - **Settings → General → Mobile TV On → Turn on via Wi-Fi → On** (and optionally *Quick Start+* → On).
4. **Accept the Pairing Prompt**: On first connection, look at your TV screen and press **Allow / Yes** using your original remote once. PulseRemote securely saves the pairing key in your phone's Keystore/Keychain so you will not be asked again.

> **Tip for Wake-on-LAN**: Find your TV's MAC address in **Settings → Network → Wi-Fi Connection / Wired Connection → Advanced Wi-Fi Settings**, then save it in PulseRemote under **Settings → Devices**.

---

## 2. Try Demo Mode (No TV Needed)

Don't have your TV handy? Tap **Try Demo Mode** on the welcome screen (or toggle **Demo Mode** anytime in **Settings**). It launches a realistic simulated 32" LG webOS TV with apps (Netflix, YouTube, Prime Video, Disney+ Hotstar, Spotify, Browser), HDMI 1–3 inputs, live channels, volume, mute, screen-off, touchpad, keyboard, and toast notifications.

---

## 3. Install or Build on Android

### Option A — Install the Android APK
1. [Download the latest PulseRemote APK](https://github.com/sujal848/lg-webos-remote/releases/latest/download/app-release.apk) on your Android phone.
2. Open `app-release.apk` in Downloads and tap **Install** or **Update**.
3. If discovery misses your TV, choose **Add by IP** in **Settings & TVs** and enter the IP from the TV’s network settings.

> Note: CI release APKs are signed with the standard debug key for easy personal sideloading. For Play Store distribution, configure a private release keystore via `android/key.properties`.

### Option B — Build Locally with Flutter
Prerequisites: [Flutter 3.24+](https://docs.flutter.dev/get-started/install), Java 17, and the Android SDK.

```bash
cd lg-webos-remote

# First time only, if android/gradlew is not present yet:
# flutter create --org com.pulseremote --project-name pulse_remote --platforms=android .
# (Keep the existing custom files in android/app/src/ if prompted, or back them up first.)

flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Install the APK onto a USB-connected phone (with USB Debugging enabled):

```bash
flutter install
# or directly:
adb install build/app/outputs/flutter-apk/app-release.apk
```

---

## 4. Build on iOS

### Option A — Download Unsigned IPA from GitHub Actions
1. In the **Actions** tab, download **`pulseremote-ios-unsigned`** from the latest successful run.
2. Unzip it to find `PulseRemote-unsigned.ipa` (and `Runner.app`).
3. Sideload `PulseRemote-unsigned.ipa` onto your iPhone using AltStore, Sideloadly, or Xcode signing with your own Apple ID.

### Option B — Build Locally on macOS with Xcode
Prerequisites: macOS, Xcode, and [Flutter 3.24+](https://docs.flutter.dev/get-started/install).

```bash
cd lg-webos-remote

# First time only, if ios/Runner.xcodeproj is not present yet:
# Generate into a temp folder and copy Runner.xcodeproj & Runner.xcworkspace into ios/
# so custom Info.plist, AppDelegate.swift, and AppIcon assets stay untouched.

flutter pub get
flutter build ios --release --no-codesign
```

To run directly on a physical iPhone, open `ios/Runner.xcworkspace` in Xcode, set **Bundle Identifier** to `com.pulseremote.app` (or your own reverse-domain ID), select your Apple Team under **Signing & Capabilities**, and press **Run**.

> **iOS Platform Note**: Apple does not permit public apps to silently intercept hardware volume buttons, so the hardware volume rocker toggle works on **Android only** and safely no-ops on iOS.

---

## 5. Troubleshooting

| Issue | What to try |
| --- | --- |
| **TV not found by "Find My TV"** | Make sure phone and TV are on the same Wi-Fi network (disable VPN and Guest/client-isolation Wi-Fi). On iOS, verify **Settings → PulseRemote → Local Network** is enabled. You can always add the TV by IP address manually. |
| **Connection fails or times out** | Confirm **LG Connect Apps** is turned **On** on the TV. For older webOS models (pre-2020), try turning **Use TLS (`wss://:3001`)** off so it connects on port `3000`. |
| **Pairing prompt doesn't appear** | Restart the TV (unplug for 30 seconds if needed), confirm the TV is awake, and retry connecting from PulseRemote. |
| **Wake-on-LAN doesn't turn TV on** | Enable **Mobile TV On → Turn on via Wi-Fi** on the TV and double-check the TV's MAC address in **PulseRemote → Settings → Devices**. Some TVs disable Wi-Fi wake unless *Quick Start+* is enabled. |
| **Hardware volume buttons don't control TV** | Check **Settings → Controls → Hardware Volume Buttons** is turned On (Android only). It is active while PulseRemote is open in the foreground. |
| **Certificate changed error (TLS)** | If your TV firmware reset or regenerated its self-signed certificate, remove and re-add the TV in **Settings → Devices** to pin the new certificate fingerprint. |

---

## Architecture & Spec

See [docs/specs/2026-12-21-lg-webos-remote-design.md](docs/specs/2026-12-21-lg-webos-remote-design.md) for the full design specification and security model, and [docs/CONTRACT.md](docs/CONTRACT.md) for shared module interfaces.
