#!/usr/bin/env bash
# Test, build and sign the APK here, upload it, then push main and publish.
# Use this instead of `git push`: nothing is pushed until the APK is uploaded.
set -euo pipefail
cd "$(dirname "$0")/.."

# SHA-256 of the permanent signing certificate (public, not a secret).
CERT=deb40c1a4286860c8168aa6a39614add65f6fc6579b6c38921e8bbd0a1840619
REPO=TAKIGOKUL/GateBuster
APK=build/app/outputs/flutter-apk/app-release.apk

die() { echo "Stopped: $*" >&2; exit 1; }

# The app needs Flutter 3.50.4 or newer; prefer the copy kept for it.
if [ -x "$HOME/development/flutter-3.50.4/bin/flutter" ]; then
  export PATH="$HOME/development/flutter-3.50.4/bin:$PATH"
fi

[ -f "$HOME/keystores/gate-blaster/key.properties" ] || die "the signing key is not on this computer."
[ -z "$(git status --porcelain)" ] || die "commit your changes first."
git fetch -q origin main
git merge-base --is-ancestor origin/main HEAD || die "GitHub has newer commits; run git pull first."
commit=$(git rev-parse HEAD)

last=$(gh release list -R "$REPO" -L 200 --json tagName \
  -q '[.[].tagName | select(test("^build-[0-9]+$")) | ltrimstr("build-") | tonumber] | max // 0')
# Also remember it here: Android refuses a lower number than the installed
# one, and releases can be deleted or renamed on GitHub.
seen="$HOME/keystores/gate-blaster/last-build"
if [ -f "$seen" ] && [ "$(cat "$seen")" -gt "$last" ]; then last=$(cat "$seen"); fi
build=$((last + 1))

echo "Testing..."
flutter pub get >/dev/null
flutter test --reporter failures-only

echo "Building build $build..."
# Phones are ARM; leaving out x86_64 (emulators) saves about 50 MB.
flutter build apk --release --build-number="$build" \
  --target-platform android-arm,android-arm64

sdk=$(sed -n 's/^sdk.dir=//p' android/local.properties)
apksigner=$(find "$sdk/build-tools" -maxdepth 2 -name apksigner | sort -V | tail -n 1)
[ -n "$apksigner" ] || die "apksigner was not found in the Android SDK."
certs=$("$apksigner" verify --print-certs "$APK") || die "the APK is not signed."
grep -q "$CERT" <<<"$certs" || die "the APK is signed with the wrong key."

[ -z "$(git status --porcelain)" ] && [ "$(git rev-parse HEAD)" = "$commit" ] \
  || die "the code changed during the build; run this again."
cp "$APK" build/gate-blaster.apk

# The release stays a hidden draft until main is pushed.
echo "Uploading..."
tag="build-$build"
gh release create "$tag" -R "$REPO" --draft --title "Gate Blaster build $build" \
  --notes "Android: download gate-blaster.apk and open it on the phone. If it will not install over your copy, that copy has an older key: uninstall it first (this clears its study data)."
trap 'gh release delete "$tag" -R "$REPO" --yes || true' EXIT

# A dropped connection can hang an upload for good, so limit each try.
uploaded=
for try in 1 2 3; do
  if timeout 25m gh release upload "$tag" build/gate-blaster.apk -R "$REPO" --clobber; then
    uploaded=1
    break
  fi
  echo "Upload try $try failed."
done
[ -n "$uploaded" ] || die "the APK could not be uploaded. Nothing was pushed."

echo "Pushing and publishing..."
echo "$build" > "$seen"
git push origin "$commit:refs/heads/main"
trap - EXIT
published=
for try in 1 2 3 4 5; do
  if gh release edit "$tag" -R "$REPO" --target "$commit" --draft=false --latest; then
    published=1
    break
  fi
  sleep 5
done
[ -n "$published" ] || die "main is pushed, but $tag is still a draft. Publish it on GitHub."
