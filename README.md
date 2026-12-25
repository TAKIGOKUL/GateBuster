# Gate Blaster

A calm study app for GATE CSE and GATE DA: notes with step-by-step maths, read-aloud, past questions, timed practice, flashcards and progress.

Built with Flutter for Android and the web.

## Getting the APK

The newest `gate-blaster.apk` is on this repository's Releases page, and in the app under Settings > About > Update app. Every APK built with `tool/release.sh` is signed with the same key, so each one installs over the last. Older builds had different keys and must be uninstalled first, which clears their study data.

For iPhone, run the **Build IPA** workflow by hand from the Actions tab. The IPA is unsigned: install it with AltStore or Sideloadly.

## Releasing

Commit on `main`, then run `./tool/release.sh` instead of `git push`. It runs the tests, builds the APK, checks it has the permanent key, uploads it, then pushes `main` and publishes the release. It needs the key in `~/keystores/gate-blaster/`, which is only on the owner's laptop. Never commit the key.

## Reading voice

On Android, notes are read by [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) by Supertone Inc., run on the phone with sherpa-onnx after one download. Its speech is computer-generated.

## Building it yourself

```
flutter pub get
flutter build apk --release
```

The APK lands in `build/app/outputs/flutter-apk/app-release.apk`.
