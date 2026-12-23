<div align="center">

<img src="assets/icon/app_icon.png" alt="Desk Calculator Icon" width="108" height="108" />

# Desk Calculator

**A calm, minimal Android calculator combining standard & scientific math, university CGPA tracking, and AI camera problem solving.**

[![Platform](https://img.shields.io/badge/Platform-Android-143A66?style=flat-square&logo=android&logoColor=white)](https://github.com/Rezuan-Hassan/DeskCalculator/releases/latest)
[![Flutter](https://img.shields.io/badge/Flutter-3.47+-D95D2B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.13+-143A66?style=flat-square&logo=dart&logoColor=white)](https://dart.dev)
[![Tests](https://img.shields.io/badge/Tests-10%20Passing-2B8A5B?style=flat-square)](#verification)
[![Latest Release](https://img.shields.io/github/v/release/Rezuan-Hassan/DeskCalculator?style=flat-square&color=D95D2B&label=Download%20APK)](https://github.com/Rezuan-Hassan/DeskCalculator/releases/latest)

[Download APK](https://github.com/Rezuan-Hassan/DeskCalculator/releases/latest) · [Features](#features) · [Architecture](#architecture) · [Build From Source](#build-from-source) · [Security](#security--privacy)

</div>

---

## Overview

**Desk Calculator** is a distraction-free Flutter mobile app designed around warm cream surfaces (`#F7F3EC`), deep cobalt navy typography (`#143A66`), soft warm sand operators (`#ECE6DC`), and burnt terracotta accents (`#D95D2B`). Every screen avoids clutter and omits unnecessary chrome, including keeping the in-app interface free of the app title itself.

---

## Download

Grab the latest Android APK directly from the [GitHub Releases](https://github.com/Rezuan-Hassan/DeskCalculator/releases/latest) page:

- **Latest Build:** `DeskCalculator-v1.0.1.apk` (`v1.0.1`)
- **Requirements:** Android device with Camera permission (optional, only used for AI Math Scan) and internet access (only used for Gemini requests).

---

## Features

### Standard Calculator (Portrait)
- **Mid-expression editing:** Tap anywhere inside the equation to reposition the cursor and fix typos without clearing the entire expression.
- **Live real-time preview:** Instant calculated result beneath the input before pressing `=`.
- **Auto-scaling display:** Tabular numerals (`FontFeature.tabularFigures()`) prevent jittering, with smooth scaling and horizontal scroll fallback for long equations.
- **Memory operations:** `mc`, `m+`, `m-`, and `mr` with a subtle active-memory indicator.
- **Persistent history:** Stored locally on device; tap any past calculation to insert its result, or swipe to remove entries.
- **Tactile feedback:** `AnimatedScale` press physics (`0.94` over 80ms) paired with light haptic taps for digits and medium haptics for operators and `=`.

### Scientific Calculator (Landscape)
- Triggered automatically when rotating the phone **or** manually via the toolbar rotate toggle (works even with auto-rotate turned off).
- Full **8 × 6** compact pill keypad featuring:
  - Parentheses, powers (`x²`, `x³`, `xʸ`, `10ˣ`, `eˣ`, `2ˣ`), reciprocals (`1/x`), and factorials (`x!`).
  - Roots (`√`, `∛`, `ʸ√x`) and logarithms (`lg`, `ln`, `log₂`).
  - Trigonometric (`sin`, `cos`, `tan`) and hyperbolic (`sinh`, `cosh`, `tanh`) functions with `2nd` inverse mode.
  - `Deg` / `Rad` angle mode toggle, `π`, `e`, `EE`, and `Rand`.

### University CGPA Calculator
- **Cumulative CGPA overview:** Displays live CGPA, total completed credits, and saved semester count.
- **Previous baseline & target planner:** Expandable section to include prior CGPA/credits and calculate the exact SGPA required to hit a target CGPA.
- **Manual editable courses:** Type course codes, decimal credits (e.g., `3` or `1.5`), and CG values (`0.00–4.00`) directly with live SGPA updates and range validation.
- **Persistent semester history:** Save, edit, or delete past semesters and see cumulative CGPA recalculate immediately. Draft inputs are saved automatically while editing.

### AI Camera Math Solver
- Ultra-clean cream screen with a centered **1.6 : 1** rectangular viewfinder and flash toggle.
- **On-device token-saving crop:** Photos are EXIF-oriented, cropped strictly to the viewfinder bounds inside a background isolate, resized to max `1024px` wide, and JPEG-compressed (`80%` quality) before upload.
- **Review before sending:** Freeze the cropped frame and choose retake (`✕`) or solve (`✓`).
- **Answer-first Gemini integration:** Uses the user's own Gemini API key with `gemini-3.5-flash-lite` to return only the simplified final answer, plus one-tap **Copy** and an optional **Show steps** button (only sends a second request when tapped).

### Minimal Encrypted Settings
- Strictly minimal page containing **only** a back arrow and the Gemini API key manager.
- Live status indicator (`Key is working`, `Key is not working`, `Key saved — tap Test Key to check`, or `No key saved`).
- **Non-viewable by design:** Custom dot-masked input (`obscureText: false` so Android/OEM keyboards allow press-and-hold paste) with no eye/reveal icon, copy/cut blocked, and fixed masked dots when saved without reloading the raw key back into the text controller.
- Supports **Save**, **Edit**, **Delete**, and **Test Key** actions.

---

## Color Palette

| Role | Hex | Preview |
| :--- | :--- | :--- |
| Primary Background | `#F7F3EC` | Warm creamy off-white |
| Cards & Number Keys | `#FFFFFF` | Warm pure white |
| Operator Keys & Pill Track | `#ECE6DC` | Soft warm sand |
| Primary Text & Digits | `#143A66` | Deep cobalt navy |
| Muted Secondary Text | `#6B7E96` | Soft slate blue |
| Input Placeholder | `#7FA3C7` | Soft light blue |
| Primary Accent (`=`, `AC`, CTAs) | `#D95D2B` | Burnt terracotta orange |

---

## Architecture

```text
lib/
├── main.dart                         # App entry point & global theme configuration
├── theme/
│   └── app_theme.dart                # Palette, Plus Jakarta Sans typography, shadows & surfaces
├── logic/
│   └── calculator_engine.dart        # ShuntingYardParser math engine (PEMDAS, trig, memory, roots)
├── models/
│   ├── calculation_history.dart      # History item serialization model
│   └── semester_model.dart           # Course, semester, baseline & CGPA calculation models
├── services/
│   ├── storage_service.dart          # Local persistence via shared_preferences
│   ├── api_key_service.dart          # Encrypted key storage via flutter_secure_storage
│   └── ai_math_service.dart          # Isolated Gemini REST client & key verification
├── widgets/
│   └── tactile_key.dart              # AnimatedScale + haptic feedback keypad button
└── screens/
    ├── home_shell.dart               # Shared top bar & Calculate/CGPA segmented pill shell
    ├── calculator_screen.dart        # Portrait standard & landscape scientific calculator
    ├── cgpa_screen.dart              # University SGPA, CGPA & target planner
    ├── math_camera_screen.dart       # Cropped viewfinder & Gemini vision solver
    └── settings_screen.dart          # Minimal encrypted Gemini API key manager
```

---

## Build From Source

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) `3.47+` (Dart `3.13+`)
- Android SDK & JDK 17

### Setup & Run
```bash
git clone https://github.com/Rezuan-Hassan/DeskCalculator.git
cd DeskCalculator
flutter pub get
dart run flutter_launcher_icons
flutter run
```

### Build Release APK
```bash
flutter build apk --release
```

Output path:
```text
build/app/outputs/flutter-apk/app-release.apk
```

> **Windows Note:** If your Flutter Pub cache (`C:\`) and repository (`D:\`) are on different drives, `android/gradle.properties` already includes `kotlin.incremental=false` to prevent Kotlin incremental cache path errors.

---

## Verification

```bash
flutter analyze
flutter test
```

- `flutter analyze`: **No issues found**
- `flutter test`: **10/10 passing** (PEMDAS, implicit multiplication, auto-closed previews, Deg/Rad trig & inverse trig, hyperbolics, logs, factorials, roots, memory, SGPA/CGPA/target math, Settings dot-masked paste & non-viewable security check, LaTeX/Markdown math sanitizer, and portrait/landscape layout checks)

---

## Security & Privacy

- **Zero hardcoded API keys:** No secrets are stored in source code, Android configs, or Git history.
- **Encrypted local storage:** User-provided Gemini API keys are stored using `flutter_secure_storage` with Android `EncryptedSharedPreferences`.
- **Non-viewable input:** Saved keys are never loaded back into text fields, cannot be revealed or copied from Settings, and are never printed to logs or included in error messages.
- **Header authentication:** Outbound requests send the key via the `x-goog-api-key` HTTP header rather than query parameters.
- **Minimal image transfer:** Camera photos are cropped strictly to the viewfinder frame, resized, and deleted from temporary cache immediately after processing.

---

## Author

**Rezuan Hassan**
- GitHub: [@Rezuan-Hassan](https://github.com/Rezuan-Hassan)
- Repository: [DeskCalculator](https://github.com/Rezuan-Hassan/DeskCalculator)
