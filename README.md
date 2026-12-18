# MessengerChatHeads (iOS 16.5.1 / Dopamine Roothide)

Android-style floating **Chat Heads** for **Facebook Messenger** (`com.facebook.Messenger`) on iOS 16.5.1 (iPhone 11 / `arm64e`, Dopamine Roothide jailbreak).

## Features
- **Floating Draggable Chat Heads**: Intercepts incoming `com.facebook.Messenger` notifications in `SpringBoard` (`NCNotificationDispatcher`) and displays circular avatar bubbles with unread count badges.
- **Snap-to-Edge Physics & Safe Areas**: Automatically snaps heads to the left or right screen edge while respecting the iPhone 11 notch and home indicator.
- **Drag-to-Dismiss**: Drag any head to the bottom `✕` target (with haptic feedback) to dismiss it.
- **Expanded Quick-Reply Panel**: Tap a head to fan all active heads into a top row and open a floating chat card with message history, inline quick-reply (via iOS notification reply action), and an **Open** button to jump directly to the thread in Messenger.
- **Settings Bundle**: Configure head size, max heads, edge snapping, unread badges, haptics, and test with **Spawn Test Chat Head**.

## Project Structure
- `Makefile`, `control`, `MessengerChatHeads.plist` — Theos roothide build & SpringBoard filter
- `src/Tweak.x` — Logos hooks for `NCNotificationDispatcher` & Darwin notification listeners
- `src/MCHManager.h/.m` — Thread/message state, avatar extraction, inline reply & deep-link launcher
- `src/MCHWindow.h/.m` — `UIWindowScene`-aware touch-passthrough overlay window & layout controller
- `src/MCHHeadView.h/.m` — Draggable circular avatar bubble + unread badge
- `src/MCHChatPanelView.h/.m` — Floating blurred chat card + keyboard-aware reply composer
- `src/MCHPreferences.h/.m` — `NSUserDefaults` suite-based preferences (roothide-safe)
- `prefs/` — `Preferences.app` bundle (`MessengerChatHeadsPrefs`)

## Building for Dopamine Roothide
You need **Theos** with **roothide** support and an iOS 16.x SDK (on macOS, Linux/WSL2, or directly on-device):

1. Ensure your Theos installation supports `THEOS_PACKAGE_SCHEME=roothide` (e.g. `roothide/theos`).
2. Build the `.deb` package:
   ```bash
   make package
   ```
   *(If your Theos uses `rootless` + the roothide patcher instead of native `THEOS_PACKAGE_SCHEME=roothide`, build with `THEOS_PACKAGE_SCHEME=rootless make package` and convert the `.deb` with `roothide` Patcher on-device.)*
3. Copy the resulting `.deb` from `packages/` to your iPhone 11 and install it via **Sileo** or **Zebra**, then **Respring**.
4. Open **Settings → Messenger Chat Heads** and tap **Spawn Test Chat Head** to verify the overlay immediately.
