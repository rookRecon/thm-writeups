#!/usr/bin/env bash
#
# ohsint_recon.sh — convenience wrapper for the OhSINT solve path.
# Educational use against the sanctioned TryHackMe training room only.
#
# Usage:
#   ./ohsint_recon.sh <image.jpg> [username] [bssid]
#
# Requires: exiftool, maigret (or sherlock), curl, jq
# WiGLE lookup needs an encoded API token in $WIGLE_TOKEN
#   export WIGLE_TOKEN="your-encoded-token"   # from your WiGLE account page

set -euo pipefail

IMG="${1:-}"
USER_SEL="${2:-}"
BSSID="${3:-}"

if [[ -z "$IMG" ]]; then
  echo "usage: $0 <image.jpg> [username] [bssid]" >&2
  exit 1
fi

echo "==> [1] Metadata triage (identity/location fields)"
exiftool -Artist -Copyright -Comment -XMP:all -GPS:all "$IMG" || true
echo

# If no username was passed, try to auto-extract it from Copyright/Artist
if [[ -z "$USER_SEL" ]]; then
  USER_SEL="$(exiftool -s3 -Copyright -Artist "$IMG" 2>/dev/null | head -n1 | tr -d '[:space:]')"
  [[ -n "$USER_SEL" ]] && echo "==> auto-extracted selector: $USER_SEL"
fi

if [[ -n "$USER_SEL" ]]; then
  echo "==> [2] Username enumeration: $USER_SEL"
  if command -v maigret >/dev/null 2>&1; then
    maigret "$USER_SEL" --html || true
  elif command -v sherlock >/dev/null 2>&1; then
    sherlock "$USER_SEL" || true
  else
    echo "    (install maigret or sherlock for enumeration)"
  fi
  echo
fi

if [[ -n "$BSSID" ]]; then
  echo "==> [4] BSSID geolocation via WiGLE: $BSSID"
  if [[ -z "${WIGLE_TOKEN:-}" ]]; then
    echo "    set \$WIGLE_TOKEN to query the WiGLE API" >&2
  else
    curl -s "https://api.wigle.net/api/v2/network/search?netid=${BSSID}" \
      -H "Authorization: Basic ${WIGLE_TOKEN}" \
      -H "Accept: application/json" \
    | jq '.results[] | {ssid, city, region, country, trilat, trilong}' || true
  fi
  echo
fi

echo "==> done. For the WordPress hidden-text step, run manually:"
echo "    curl -s <blog-url> | grep -iE 'password|gmail|email'"
