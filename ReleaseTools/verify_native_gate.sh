#!/bin/bash
# Xcode build-phase gate for the pinned AirLift native archive.
# Exits 0 only when every object in the archive targets <= the app deployment target.
#
#   usage: verify_native_gate.sh --archive <path> [--platform device|simulator] [--max-ios 16.0]
#          verify_native_gate.sh <archive> [device|simulator] [max-ios]      (legacy positional)
#
# AIRLIFT_ALLOW_IOS18_ARCHIVE=1 downgrades the compatibility failure to a warning
# so a local UI build can run before the Rust archive is rebuilt. A build produced
# with that flag must never be shipped: the objects were compiled for iOS 18 and
# can reference symbols that do not exist on iOS 16.
set -uo pipefail

ARCHIVE=""
PLATFORM=""
MAX_IOS=""
POSITION=0
while [ $# -gt 0 ]; do
  case "$1" in
    --archive) ARCHIVE="${2:-}"; shift 2 || shift ;;
    --archive=*) ARCHIVE="${1#*=}"; shift ;;
    --platform) PLATFORM="${2:-}"; shift 2 || shift ;;
    --platform=*) PLATFORM="${1#*=}"; shift ;;
    --max-ios) MAX_IOS="${2:-}"; shift 2 || shift ;;
    --max-ios=*) MAX_IOS="${1#*=}"; shift ;;
    -h|--help) sed -n '2,4p' "$0"; exit 0 ;;
    -*) echo "error: [native-gate] unknown option: $1" >&2; exit 2 ;;
    *) POSITION=$((POSITION + 1))
       if [ "$POSITION" = "1" ]; then [ -n "$ARCHIVE" ] || ARCHIVE="$1"
       elif [ "$POSITION" = "2" ]; then [ -n "$PLATFORM" ] || PLATFORM="$1"
       elif [ "$POSITION" = "3" ]; then [ -n "$MAX_IOS" ] || MAX_IOS="$1"
       fi
       shift ;;
  esac
done
: "${PLATFORM:=device}"
: "${MAX_IOS:=16.0}"
if [ -z "$ARCHIVE" ]; then
  echo "error: [native-gate] archive path required (--archive <path>)" >&2
  exit 2
fi
HERE="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$ARCHIVE" ]; then
  echo "error: [native-gate] archive not found: $ARCHIVE" >&2
  exit 1
fi

SHA="$(shasum -a 256 "$ARCHIVE" 2>/dev/null | cut -d' ' -f1)"
[ -n "$SHA" ] || SHA="$(sha256sum "$ARCHIVE" 2>/dev/null | cut -d' ' -f1)"
echo "[native-gate] $PLATFORM archive: $ARCHIVE"
echo "[native-gate] size: $(wc -c <"$ARCHIVE") bytes, sha256 ${SHA:-unknown}"

OUTPUT="$(python3 "$HERE/verify_native_compatibility.py" --archive "$ARCHIVE" \
  --platform "$PLATFORM" --max-ios "$MAX_IOS" 2>&1)"
STATUS=$?

if [ "$STATUS" -eq 0 ]; then
  echo "[native-gate] OK $OUTPUT"
  exit 0
fi

echo "error: [native-gate] $OUTPUT" >&2
case "$OUTPUT" in
  *"incompatible objects"*)
    echo "error: [native-gate] AirliftFFI was built for a newer iOS than the app deployment target ($MAX_IOS)." >&2
    echo "error: [native-gate] rebuilding the archive on macOS fixes it: bash ReleaseTools/build_airlift_compat.sh (needs rustup + Xcode)." >&2
    ;;
esac

if [ "${AIRLIFT_ALLOW_IOS18_ARCHIVE:-0}" = "1" ]; then
  echo "warning: [native-gate] continuing because AIRLIFT_ALLOW_IOS18_ARCHIVE=1 - local UI build only, do NOT ship this app." >&2
  exit 0
fi

exit 1
