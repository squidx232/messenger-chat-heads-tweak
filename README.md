<p align="center">
  <img src="assets/icon.png" width="128" alt="BubblePop Icon" />
</p>

<h1 align="center">BubblePop</h1>

<p align="center">
  <strong>Float your Facebook Messenger chats anywhere on iOS 16 (Dopamine Roothide)</strong><br/>
  Developed by <a href="https://github.com/squidx232">squidx232</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/version-1.1.0-4F46E5?style=flat-square" alt="Version 1.1.0" />
  <img src="https://img.shields.io/badge/iOS-16.0--16.5.1%2B-0084FF?style=flat-square" alt="iOS 16" />
  <img src="https://img.shields.io/badge/Jailbreak-Dopamine%20Roothide-purple?style=flat-square" alt="Dopamine Roothide" />
  <img src="https://img.shields.io/badge/Arch-arm64%20%2F%20arm64e%20(NewABI)-black?style=flat-square" alt="arm64e NewABI" />
</p>

---

## Overview

**BubblePop** brings the classic Android Facebook Messenger floating **Chat Heads** experience to jailbroken iOS 16 devices. Incoming Messenger notifications in `SpringBoard` automatically pop up draggable circular avatar bubbles that float over any app or the Home Screen, complete with unread badges, snap-to-edge physics, drag-to-dismiss, and a frosted quick-reply panel.

## Screenshots

<p align="center">
  <img src="assets/screenshot-head.png" width="260" alt="Floating BubblePop Chat Head" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="assets/screenshot-panel.png" width="260" alt="BubblePop Quick-Reply Panel" />
</p>

## Features

- **Floating Draggable Bubbles:** Hooks `NCNotificationDispatcher` in `SpringBoard` for `com.facebook.Messenger` to display circular sender avatars with live unread count badges (and automatic monogram fallbacks).
- **Snap-to-Edge Physics & Safe Areas:** Smooth spring physics snap bubbles to the left or right screen edge while respecting the notch and home indicator on Face ID devices (iPhone 11 and newer).
- **Drag-to-Dismiss:** Drag any bubble toward the bottom `✕` target (with haptic feedback) to dismiss the thread.
- **Frosted-Glass Quick-Reply Panel:** Tap a bubble to fan active threads into a top row and open a keyboard-aware chat card with message history, inline reply (via iOS notification actions), and an **Open** button to jump directly into the conversation in Messenger.
- **Settings Integration:** Configure bubble size, max concurrent bubbles, edge snapping, unread badges, haptics, and banner suppression in **Settings → BubblePop**, or test immediately with **Spawn Test Bubble**.

## Installation

1. Download the latest `.deb` from [**GitHub Releases**](https://github.com/squidx232/messenger-chat-heads-tweak/releases).
2. Open the `.deb` in **Sileo** or **Zebra** and tap **Install**.
3. **Respring** your device.
4. Open **Settings → BubblePop** to customize options or tap **Spawn Test Bubble**.

## Building from Source

This repository includes an automated GitHub Actions workflow ([`.github/workflows/build.yml`](.github/workflows/build.yml)) that compiles **BubblePop** with `roothide/theos` (`THEOS_PACKAGE_SCHEME=roothide`) and **NewABI `arm64e` (`0x80000002`)**, verifies the Mach-O headers and `@loader_path/.jbroot/` library links, removes older `.deb` assets, and publishes the latest `.deb` directly to GitHub Releases.

To build locally with `roothide/theos`:
```bash
make package FINALPACKAGE=1
```

## Project Structure

- `Makefile`, `control`, `BubblePop.plist` — Theos roothide build, Sileo metadata/depiction, and SpringBoard filter
- `src/Tweak.x` — Logos hooks for `NCNotificationDispatcher` & Darwin notification listeners
- `src/MCHManager.h/.m` — Thread/message state, avatar extraction, inline reply & deep-link launcher
- `src/MCHWindow.h/.m` — `UIWindowScene`-aware touch-passthrough overlay window & layout controller
- `src/MCHHeadView.h/.m` — Draggable circular avatar bubble + unread badge
- `src/MCHChatPanelView.h/.m` — Floating blurred chat card + keyboard-aware reply composer
- `src/MCHPreferences.h/.m` — Roothide-safe `NSUserDefaults` suite preferences
- `prefs/` — `Preferences.app` bundle (`BubblePopPrefs`)
- `depiction/sileo.json` — Sileo native depiction

## Credits

- **Developer:** [squidx232](https://github.com/squidx232)
- Built with [roothide/theos](https://github.com/roothide/theos)
