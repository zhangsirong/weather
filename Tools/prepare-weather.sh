#!/bin/bash
# Run once per target on every build, including an incremental Archive.
set -euo pipefail
umask 077
tool="$HOME/Library/Application Support/PigWeather/WeatherBuild.app/Contents/MacOS/WeatherBuild"
header="$SCRIPT_OUTPUT_FILE_0"
asset="$SCRIPT_OUTPUT_FILE_1"
mkdir -p "$(dirname "$header")" "$(dirname "$asset")"

if [[ -x "$tool" ]]; then
    "$tool" --seal "$PRODUCT_BUNDLE_IDENTIFIER" "$MARKETING_VERSION" "$CURRENT_PROJECT_VERSION" "$header" "$asset"
elif [[ "$CONFIGURATION" == Debug && "$PLATFORM_NAME" == iphonesimulator ]]; then
    # A public checkout supports offline fixture tests without the developer's account.
    printf 'static const unsigned char ZSRWeatherMaterial[] = {0};\n' > "$header"
    : > "$asset"
else
    echo "error: Run Tools/install-weather-build.sh on the signing Mac before building PigWeather."
    exit 1
fi
# Match the other signed bundle resources after installation. Only ciphertext ships.
chmod 0644 "$asset"
