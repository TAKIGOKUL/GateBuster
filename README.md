# Gate Blaster

A calm study app for GATE CSE and GATE DA: notes with step-by-step maths, read-aloud, past questions, timed practice, flashcards and progress.

Built with Flutter for Android and the web.

## Getting the APK

Every push to `main` runs the **Build APK** workflow. The newest APK is attached to the latest release on this repository's Releases page, and to the workflow run as the `gate-blaster-apk` artifact.

## Building it yourself

```
flutter pub get
flutter build apk --release
```

The APK lands in `build/app/outputs/flutter-apk/app-release.apk`.
