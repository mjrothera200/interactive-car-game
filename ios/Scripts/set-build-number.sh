#!/bin/sh
# Sets the app's build number (CFBundleVersion) from ios/BuildNumber.txt, which holds the LAST build number used.
# Release builds (Product > Archive, or any Release build) add one to it first, so every archive you upload to
# TestFlight gets a new, higher number. Debug builds (Run on a phone or the simulator) use the current number
# and do not change the file. To renumber by hand, edit BuildNumber.txt; XcodeGen never touches that file.
# To count every build instead, remove the Release check below.
set -e
FILE="${SRCROOT}/BuildNumber.txt"
[ -f "$FILE" ] || echo 0 > "$FILE"
N=$(tr -dc '0-9' < "$FILE")
[ -n "$N" ] || N=0
if [ "${CONFIGURATION}" = "Release" ]; then
  N=$((N + 1))
  echo "$N" > "$FILE"
fi
SHOWN=$N
[ "$SHOWN" -ge 1 ] || SHOWN=1
PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
# The processed Info.plist has no CFBundleVersion when the build setting behind it is empty, so Set can fail: Add it then.
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $SHOWN" "$PLIST" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $SHOWN" "$PLIST"
echo "Build number: $SHOWN"
