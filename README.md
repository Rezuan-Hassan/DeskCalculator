# Core Calculator

A calm, minimal Flutter Android calculator combining a standard & landscape scientific calculator, a university SGPA/CGPA planner, and an AI camera math solver powered by your own Gemini API key.

## Features
- **Portrait Standard Calculator:** Editable mid-expression cursor input, live real-time preview, memory keys (`mc`, `m+`, `m-`, `mr`), persistent calculation history, and tactile haptic physics.
- **Landscape Scientific Calculator:** Full 8×6 layout accessible via auto-rotate or manual toggle, with Deg/Rad trig, hyperbolic & inverse functions (`2nd` mode), logarithms, factorials, roots, powers, `π`, `EE`, and `Rand`.
- **University CGPA Calculator:** Editable semester courses (code, credits, CG 0.00–4.00), live SGPA, cumulative CGPA, optional previous CGPA & target CGPA calculator, and persistent saved semester history.
- **Camera Math Solver:** Centered rectangular viewfinder that crops strictly to the frame, resizes & compresses locally, and sends to Gemini (`gemini-3.5-flash-lite`) for answer-only solving with optional one-tap **Show steps**.
- **Minimal Encrypted Settings:** API key is stored locally via `flutter_secure_storage`, always obscured with no reveal or copy option.

## Getting Started

```bash
flutter pub get
dart run flutter_launcher_icons
flutter run
```

## Build Release APK

```bash
flutter build apk --release
```

The APK will be generated at `build/app/outputs/flutter-apk/app-release.apk`.

## Security Notes
- No API keys are hardcoded or committed to this repository.
- Users provide their own Gemini API key inside Settings; it is encrypted locally using Android EncryptedSharedPreferences and never displayed back or logged.
