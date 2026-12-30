#!/bin/bash
# Quiet pictures of the Mac app with invented sample data: each page opens by itself (launch arguments),
# behind the other windows, and closes again. Needs no click and no fingerprint.
#   Tools/mac-pictures.sh <built .app> <out-folder>
# Build the copy under its own name and without the sandbox first (a copy with the real name shares the
# real app's folder):
#   xcodebuild build -project AMSReuseCompanion.xcodeproj -scheme AMSReuseCompanion -destination 'platform=macOS' \
#     -derivedDataPath <dd> PRODUCT_BUNDLE_IDENTIFIER=com.schabbauer.AMSReuseCompanion.lookcheck \
#     CODE_SIGN_IDENTITY=- CODE_SIGN_ENTITLEMENTS="" CODE_SIGNING_REQUIRED=NO
set -e
APP="$1"; OUT="$2"; HERE="$(cd "$(dirname "$0")" && pwd)"
[ -d "$APP" ] && [ -n "$OUT" ] || { echo "usage: mac-pictures.sh <built .app> <out-folder>"; exit 1; }
mkdir -p "$OUT"
WINID="${TMPDIR:-/tmp}/AMSReuseCompanion-winid"
swiftc -O "$HERE/winid.swift" -o "$WINID"
[ -x "$WINID" ] || { echo "window finder not built"; exit 1; }
caffeinate -d -t 300 & CAF=$!
shot() {
  n=$1; shift
  # Joined arguments (-open:hole): a bare word would be taken for a file to open, and no window would show.
  open -g -n "$APP" --args -ApplePersistenceIgnoreState YES -demo "$@"; sleep 4
  PID=$(pgrep -n -f "$APP/Contents/MacOS/AMSReuseCompanion" || true)
  [ -n "$PID" ] || { echo "not started: $n"; return; }
  # A sheet is its own window: take the biggest id last, so the page and its sheet both get a picture.
  i=0
  for WID in $("$WINID" "$PID" | cut -d' ' -f1); do i=$((i+1)); screencapture -x -o -l"$WID" "$OUT/$n-$i.png" || echo "no picture: $n"; done
  [ $i -gt 0 ] || echo "no window: $n"
  kill "$PID" 2>/dev/null || true; sleep 1
}
shot 61-home -look:light
shot 62-vehicle -look:light -open:vehicle
shot 63-vehicle-night -look:dark -open:vehicle
shot 64-icons -look:light -open:vehicle -sheet:item -look-open:yes
shot 65-icons-night -look:dark -open:vehicle -sheet:item -look-open:yes
shot 66-card -look:light -open:vehicle -sheet:card
shot 67-costs -look:light -open:costs
shot 68-workshops -look:dark -open:workshops
shot 69-settings -look:light -open:settings
shot 70-tyres -look:light -open:tyres
kill $CAF 2>/dev/null || true
ls "$OUT" | wc -l
