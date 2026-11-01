#!/bin/bash
# Android lokal bauen. Aufruf aus dem Projektordner: tools/mobil/export.sh apk|aab|pck <zielordner>
# SDK, JDK und Debug-Schlüssel liegen außerhalb des Repos, Editor-Einstellungen in eigenem Ordner.
# Für einen Release-Schlüssel GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER, _PASSWORD setzen.
set -euo pipefail
was=${1:?apk, aab oder pck}
ziel=$(realpath -m "${2:?Zielordner}")
mkdir -p "$ziel"
export ANDROID_HOME=${ANDROID_HOME:-$HOME/.local/opt/android-sdk}
export JAVA_HOME=${JAVA_HOME:-$HOME/.local/opt/jdk-17}
cache=${FLOORBALL_CACHE:-$HOME/.cache/floorball-mobil}
store=$cache/debug.keystore
if [ ! -f "$store" ]; then
	mkdir -p "$cache"
	"$JAVA_HOME/bin/keytool" -genkeypair -v -keystore "$store" -alias androiddebugkey -keyalg RSA -keysize 2048 \
		-validity 10000 -storepass android -keypass android -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH=$store GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
# Eigene Editor-Einstellungen, die von Max bleiben unberührt.
export XDG_CONFIG_HOME=$cache/config
mkdir -p "$XDG_CONFIG_HOME/godot"
cat > "$XDG_CONFIG_HOME/godot/editor_settings-4.7.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
EOF
python3 tools/mobil/version.py
gd=${GODOT:-godot}
# Kein Gradle-Daemon: Er bliebe nach dem Bau im Speicher.
export GRADLE_OPTS="-Dorg.gradle.daemon=false -Dorg.gradle.workers.max=4"
case $was in
	pck) exec "$gd" --headless --path . --export-pack "Android AAB" "$ziel/floorball27.pck" ;;
	apk) exec "$gd" --headless --path . --export-debug "Android Debug APK" "$ziel/floorball27-debug.apk" ;;
	aab)
		# Ohne eigenen Release-Schlüssel signiert der Debug-Schlüssel: taugt zum Messen, nicht für den Store.
		if [ -z "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ]; then
			export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$store GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
		fi
		# Die Gradle-Vorlage ist 200 MB groß und gehört nicht ins Repo.
		trap 'rm -rf android' EXIT
		"$gd" --headless --path . --install-android-build-template --export-release "Android AAB" "$ziel/floorball27.aab"
		[ -f "$ziel/floorball27.aab" ] ;;
	*) echo "unbekannt: $was" >&2; exit 2 ;;
esac
