<p align="center">
  <img src="assets/icon.png" width="120" alt="MessengerChatHeads Icon" />
</p>

<h1 align="center">MessengerChatHeads</h1>

<p align="center">
  <strong>Android-style floating Chat Heads for Facebook Messenger on iOS 16 (Dopamine Roothide)</strong><br/>
  Developed by <a href="https://github.com/squidx232">squidx232</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-16.0--16.5.1%2B-0084FF?style=flat-square" alt="iOS 16" />
  <img src="https://img.shields.io/badge/Jailbreak-Dopamine%20Roothide-purple?style=flat-square" alt="Dopamine Roothide" />
  <img src="https://img.shields.io/badge/Arch-arm64%20%2F%20arm64e-black?style=flat-square" alt="arm64e" />
</p>

---

## Overview

**MessengerChatHeads** brings the classic Android Facebook Messenger floating **Chat Heads** experience to jailbroken iOS 16 devices. Incoming Messenger notifications in `SpringBoard` automatically spawn draggable circular avatar bubbles that float over any app or the Home Screen, complete with unread badges, snap-to-edge physics, drag-to-dismiss, and an inline quick-reply panel.

## Screenshots

<p align="center">
  <img src="assets/screenshot-head.png" width="260" alt="Floating Chat Head" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/screenshot-panel.png" width="260" alt="Quick-Reply Panel" />
</p>

## Features

- **Floating Draggable Chat Heads:** Hooks `NCNotificationDispatcher` in `SpringBoard` for `com.facebook.Messenger` to display circular sender avatars with live unread count badges (and automatic monogram fallbacks).
- **Snap-to-Edge Physics & Safe Areas:** Smooth spring physics snap heads to the left or right screen edge while respecting the notch and home indicator on Face ID devices (iPhone 11 and newer).
- **Drag-to-Dismiss:** Drag any head toward the bottom `✕` target (with haptic feedback) to dismiss the thread.
- **Frosted-Glass Quick-Reply Panel:** Tap a head to fan active threads into a top row and open a keyboard-aware chat card with message history, inline reply (via iOS notification actions), and an **Open** button to jump directly into the conversation in Messenger.
- **Settings Integration:** Configure head size, max concurrent heads, edge snapping, unread badges, haptics, and banner suppression in **Settings → Messenger Chat Heads**, or test immediately with **Spawn Test Chat Head**.

## Installation

1. Download the latest `.deb` from [**GitHub Releases**](https://github.com/squidx232/messenger-chat-heads-tweak/releases).
2. Open the `.deb` in **Sileo** or **Zebra** and tap **Install**.
3. **Respring** your device.
4. Open **Settings → Messenger Chat Heads** to customize options or tap **Spawn Test Chat Head**.

## Building from Source

This repository includes an automated GitHub Actions workflow ([`.github/workflows/build.yml`](.github/workflows/build.yml)) that compiles the tweak with `roothide/theos` on `ubuntu-22.04` and publishes the `.deb` directly to GitHub Releases.

To build locally with `roothide/theos`:
```bash
make package FINALPACKAGE=1
```

## Project Structure

- `Makefile`, `control`, `MessengerChatHeads.plist` — Theos roothide build, Sileo metadata/depiction, and SpringBoard filter
- `src/Tweak.x` — Logos hooks for `NCNotificationDispatcher` & Darwin notification listeners
- `src/MCHManager.h/.m` — Thread/message state, avatar extraction, inline reply & deep-link launcher
- `src/MCHWindow.h/.m` — `UIWindowScene`-aware touch-passthrough overlay window & layout controller
- `src/MCHHeadView.h/.m` — Draggable circular avatar bubble + unread badge
- `src/MCHChatPanelView.h/.m` — Floating blurred chat card + keyboard-aware reply composer
- `src/MCHPreferences.h/.m` — Roothide-safe `NSUserDefaults` suite preferences
- `prefs/` — `Preferences.app` bundle (`MessengerChatHeadsPrefs`)
- `depiction/sileo.json` — Sileo native depiction

## Credits

- **Developer:** [squidx232](https://github.com/squidx232)
- Built with [roothide/theos](https://github.com/roothide/theos)
