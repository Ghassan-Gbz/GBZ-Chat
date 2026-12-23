#!/usr/bin/env bash
# Generates the Android Gradle scaffolding that matches YOUR installed Flutter version,
# then applies the GBZ Chat configuration (package id, Google Services plugin, manifest).
# Run from flutter_app/ :   bash tools/prepare_android.sh
set -euo pipefail

cd "$(dirname "$0")/.."

# 1. Generate android/ (existing files such as google-services.json are kept)
flutter create --org com.gbz --project-name gbz_chat --platforms=android . >/dev/null

APP_GRADLE=""
SETTINGS_GRADLE=""
[ -f android/app/build.gradle.kts ] && APP_GRADLE=android/app/build.gradle.kts
[ -f android/app/build.gradle ] && APP_GRADLE=${APP_GRADLE:-android/app/build.gradle}
[ -f android/settings.gradle.kts ] && SETTINGS_GRADLE=android/settings.gradle.kts
[ -f android/settings.gradle ] && SETTINGS_GRADLE=${SETTINGS_GRADLE:-android/settings.gradle}

if [ -z "$APP_GRADLE" ] || [ -z "$SETTINGS_GRADLE" ]; then
  echo "Could not find Gradle files" >&2; exit 1
fi

# 2. Package name: flutter create produced com.gbz.gbz_chat; Firebase expects com.gbz.messenger
sed -i 's/com\.gbz\.gbz_chat/com.gbz.messenger/g' "$APP_GRADLE"

# 3. minSdk 23 (required by current Firebase Android SDKs)
sed -i -E 's/minSdk(Version)? ?=? ?flutter\.minSdkVersion/minSdk = 23/' "$APP_GRADLE" || true

# 4. Google Services plugin (declarative plugins{} block, Flutter >= 3.29 templates)
if grep -q 'com.google.gms.google-services' "$SETTINGS_GRADLE"; then
  echo "google-services already declared in settings"
else
  if [[ "$SETTINGS_GRADLE" == *.kts ]]; then
    sed -i '/id("com.android.application")/a\    id("com.google.gms.google-services") version "4.4.2" apply false' "$SETTINGS_GRADLE"
    sed -i '0,/id("com.android.application")/s//id("com.android.application")\n    id("com.google.gms.google-services")/' "$APP_GRADLE"
  else
    sed -i "/id \"com.android.application\"/a\    id \"com.google.gms.google-services\" version \"4.4.2\" apply false" "$SETTINGS_GRADLE"
    sed -i "0,/id \"com.android.application\"/s//id \"com.android.application\"\n    id \"com.google.gms.google-services\"/" "$APP_GRADLE"
  fi
fi

# 5. Manifest + MainActivity in the right package directory
cp android_overrides/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
rm -rf android/app/src/main/kotlin android/app/src/main/java
mkdir -p android/app/src/main/kotlin/com/gbz/messenger
cp android_overrides/MainActivity.kt android/app/src/main/kotlin/com/gbz/messenger/MainActivity.kt

echo "---- verification ----"
grep -n "applicationId\|namespace\|minSdk" "$APP_GRADLE" || true
grep -n "google-services" "$SETTINGS_GRADLE" "$APP_GRADLE" || { echo "google-services plugin NOT applied - edit Gradle files manually (see README)" >&2; exit 1; }
test -f android/app/google-services.json && echo "google-services.json present"
echo "Android project prepared."
