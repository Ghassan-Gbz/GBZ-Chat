#!/usr/bin/env bash
# Builds the Android project for GBZ Chat on top of whatever Flutter version the
# runner has installed.
#
# Why a temporary scaffold instead of `flutter create` in place:
#   Gradle files differ between Flutter releases. Generating them in a temp
#   directory and copying them in keeps this repository free of Gradle files that
#   would rot, and guarantees the Android project always matches the SDK.
#
# Run from flutter_app/:   bash tools/prepare_android.sh
set -euo pipefail
cd "$(dirname "$0")/.."

SCAFFOLD="$(mktemp -d)"
trap 'rm -rf "$SCAFFOLD"' EXIT

echo "==> Generating a clean Android project for the installed Flutter version"
flutter create --org com.gbz --project-name gbz_chat --platforms=android "$SCAFFOLD" >/dev/null

# Keep the Firebase client config (not part of the Flutter template).
if [ -f android/app/google-services.json ]; then
  cp android/app/google-services.json "$SCAFFOLD/google-services.json"
else
  echo "!! android/app/google-services.json is missing - Google Services will fail" >&2
fi

rm -rf android
mkdir -p android
cp -a "$SCAFFOLD/android/." android/
if [ -f "$SCAFFOLD/google-services.json" ]; then
  cp "$SCAFFOLD/google-services.json" android/app/google-services.json
fi

APP_GRADLE=""
if [ -f android/app/build.gradle.kts ]; then
  APP_GRADLE=android/app/build.gradle.kts
elif [ -f android/app/build.gradle ]; then
  APP_GRADLE=android/app/build.gradle
fi

SETTINGS_GRADLE=""
if [ -f android/settings.gradle.kts ]; then
  SETTINGS_GRADLE=android/settings.gradle.kts
elif [ -f android/settings.gradle ]; then
  SETTINGS_GRADLE=android/settings.gradle
fi

if [ -z "$APP_GRADLE" ] || [ -z "$SETTINGS_GRADLE" ]; then
  echo "!! Could not find the generated Gradle files" >&2
  ls -la android android/app >&2 || true
  exit 1
fi
echo "    app gradle:      $APP_GRADLE"
echo "    settings gradle: $SETTINGS_GRADLE"

echo "==> Setting the application id to com.gbz.messenger (from google-services.json)"
sed -i 's/com\.gbz\.gbz_chat/com.gbz.messenger/g' "$APP_GRADLE"
sed -i 's/com\.gbz\.gbz_chat/com.gbz.messenger/g' "$SETTINGS_GRADLE"

echo "==> Ensuring minSdk >= 23 (required by current Firebase Android SDKs)"
if [[ "$APP_GRADLE" == *.kts ]]; then
  sed -i -E 's/minSdk = flutter\.minSdkVersion/minSdk = maxOf(23, flutter.minSdkVersion)/' "$APP_GRADLE"
  sed -i -E 's/minSdkVersion = flutter\.minSdkVersion/minSdk = maxOf(23, flutter.minSdkVersion)/' "$APP_GRADLE"
else
  sed -i -E 's/minSdkVersion flutter\.minSdkVersion/minSdkVersion Math.max(23, flutter.minSdkVersion)/' "$APP_GRADLE"
  sed -i -E 's/minSdk flutter\.minSdkVersion/minSdk Math.max(23, flutter.minSdkVersion)/' "$APP_GRADLE"
fi

echo "==> Applying the Google Services Gradle plugin"
if grep -q 'com.google.gms.google-services' "$SETTINGS_GRADLE"; then
  echo "    already declared in settings"
elif [[ "$SETTINGS_GRADLE" == *.kts ]]; then
  sed -i '/id("com.android.application")/a\    id("com.google.gms.google-services") version "4.4.2" apply false' "$SETTINGS_GRADLE"
else
  sed -i "/id 'com.android.application'/a\\    id 'com.google.gms.google-services' version '4.4.2' apply false" "$SETTINGS_GRADLE"
fi

if grep -q 'com.google.gms.google-services' "$APP_GRADLE"; then
  echo "    already applied in app"
elif [[ "$APP_GRADLE" == *.kts ]]; then
  sed -i '0,/id("com.android.application")/s//id("com.android.application")\n    id("com.google.gms.google-services")/' "$APP_GRADLE"
else
  sed -i "0,/id 'com.android.application'/s//id 'com.android.application'\\n    id 'com.google.gms.google-services'/" "$APP_GRADLE"
fi

echo "==> Installing the manifest and the launcher activity"
cp android_overrides/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
rm -rf android/app/src/main/kotlin android/app/src/main/java
mkdir -p android/app/src/main/kotlin/com/gbz/messenger
cp android_overrides/MainActivity.kt android/app/src/main/kotlin/com/gbz/messenger/MainActivity.kt

echo "==> Verification"
grep -n "applicationId\|namespace\|minSdk" "$APP_GRADLE" || true
grep -n "google-services" "$SETTINGS_GRADLE" "$APP_GRADLE" || {
  echo "!! google-services plugin was NOT applied - edit the Gradle files by hand (see README)" >&2
  exit 1
}
grep -q "com.gbz.messenger" "$APP_GRADLE" || {
  echo "!! applicationId was not rewritten to com.gbz.messenger" >&2
  exit 1
}
test -f android/app/google-services.json && echo "    google-services.json present"
test -f android/app/src/main/AndroidManifest.xml && echo "    AndroidManifest.xml present"
echo "Android project prepared."
