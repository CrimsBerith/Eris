#!/bin/bash
# iPhone 6.9" mağaza ekran görüntüleri (Türkçe ve İngilizce).
# Kullanım: scripts/take_screenshots.sh [çıktı klasörü]
# Simülatör adı ERIS_SCREENSHOT_DEVICE ile değiştirilebilir (varsayılan: iPhone 17 Pro Max).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/build/screenshots}"
DEVICE_NAME="${ERIS_SCREENSHOT_DEVICE:-iPhone 17 Pro Max}"
BUNDLE_ID="com.alfagolab.eris"
DERIVED="$ROOT/build/screenshots-dd"

find_device() {
    xcrun simctl list devices available -j | python3 -c '
import json, sys
wanted = sys.argv[1]
devices = json.load(sys.stdin)["devices"]
ios = [d for runtime, items in sorted(devices.items()) if "iOS" in runtime for d in items]
exact = [d["udid"] for d in ios if d["name"] == wanted]
promax = [d["udid"] for d in ios if "Pro Max" in d["name"]]
print((exact or promax or [""])[-1])
' "$DEVICE_NAME"
}

UDID="$(find_device)"
if [ -z "$UDID" ]; then
    echo "Uygun iPhone simülatörü bulunamadı ($DEVICE_NAME)." >&2
    exit 1
fi
echo "Simülatör: $UDID"

xcodebuild build \
    -project "$ROOT/Eris.xcodeproj" -scheme ErisIOS -configuration Debug \
    -destination "id=$UDID" -derivedDataPath "$DERIVED" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    -quiet
APP="$DERIVED/Build/Products/Debug-iphonesimulator/ErisIOS.app"

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl privacy "$UDID" grant all "$BUNDLE_ID" || true

index=0
for lang in tr en; do
    mkdir -p "$OUT/$lang"
    index=0
    for tab in chat widgets checklists memory; do
        index=$((index + 1))
        xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
        xcrun simctl launch "$UDID" "$BUNDLE_ID" \
            -hasSeenOnboarding YES -sampleDataForScreenshots YES \
            -initialTab "$tab" -eris_selected_language_v1 "$lang" \
            -AppleLanguages "($lang)" -AppleLocale "$lang" >/dev/null
        sleep 8
        xcrun simctl io "$UDID" screenshot "$OUT/$lang/iphone69_0${index}_${tab}.png"
        echo "✓ $lang/$tab"
    done
done

xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
echo "Ekran görüntüleri: $OUT"
