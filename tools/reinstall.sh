#!/bin/bash
# EV Ledger til iPhone/iPad: byg, signér og (gen)installér appen på telefonen. Ikke-interaktiv og idempotent.
#
# Med en gratis Apple-konto (personligt team) udløber appen efter 7 dage – kør scriptet igen (fx ugentligt fra
# FleetDeck, når Mac'en er hjemme på strøm), så får den 7 nye dage. Login og Keychain bevares (samme bundle-id).
#
# Brug:  tools/reinstall.sh [--device <navn|udid>] [--no-install] [--unsigned] [--test]
# Miljø: EV_TEAM_ID (ellers findes team-id'et ud fra "Apple Development"-certifikatet / Xcodes konto), EV_DEVICE.
#
# Exit: 0 ok · 2 telefonen kan ikke nås · 3 ingen Apple-konto i Xcode · 4 værktøjer mangler
#       5 bygning/test fejlede · 6 installation fejlede
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ "$(id -u)" = 0 ]; then
  U=$(stat -f %Su /dev/console 2>/dev/null || true)
  if [ -z "$U" ] || [ "$U" = root ]; then
    echo "FEJL: ingen bruger er logget ind på Mac'en (nøgleringen med certifikatet er låst)."
    exit 4
  fi
  exec launchctl asuser "$(id -u "$U")" sudo -u "$U" -H env -u SUDO_USER -u SUDO_UID -u SUDO_GID -u SUDO_COMMAND "$SELF" "$@"
fi

DEVICE="${EV_DEVICE:-}"
INSTALL=1
UNSIGNED=0
RUN_TEST=0

while [ $# -gt 0 ]; do
  case "$1" in
    --device) DEVICE="${2:-}"; shift 2 ;;
    --no-install) INSTALL=0; shift ;;
    --unsigned) UNSIGNED=1; INSTALL=0; shift ;;
    --test) RUN_TEST=1; INSTALL=0; shift ;;
    -h|--help) sed -n '2,12p' "$SELF"; exit 0 ;;
    *) echo "FEJL: ukendt valg $1"; exit 4 ;;
  esac
done

cd "$ROOT" || exit 4
mkdir -p build/logs
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
say() { echo "[$(date '+%H:%M:%S')] $*"; }

# ---------- værktøjer ----------
command -v xcodebuild >/dev/null && xcodebuild -version >/dev/null 2>&1 || {
  echo "FEJL: Xcode mangler eller er ikke gjort klar."
  exit 4
}
if ! command -v xcodegen >/dev/null; then
  if command -v brew >/dev/null; then
    say "installerer XcodeGen"
    brew install -q xcodegen >/dev/null 2>&1 || true
  fi
  command -v xcodegen >/dev/null || { echo "FEJL: XcodeGen mangler (brew install xcodegen)."; exit 4; }
fi
say "$(xcodebuild -version | head -1), XcodeGen $(xcodegen --version 2>/dev/null | awk '{print $NF}')"
xcodegen generate --quiet --spec project.yml || { echo "FEJL: xcodegen generate fejlede"; exit 5; }

COMMON=(-project EVLedger.xcodeproj -scheme EVLedger -derivedDataPath build/DerivedData)

if [ "$RUN_TEST" = 1 ]; then
  SIM=$(xcrun simctl list devices available -j | /usr/bin/python3 -c 'import json,sys
d=json.load(sys.stdin)["devices"]
for rt, devs in sorted(d.items(), reverse=True):
    if "iOS" not in rt: continue
    for dev in devs:
        if dev.get("isAvailable") and "iPhone" in dev.get("name",""):
            print(dev["udid"]); sys.exit(0)' 2>/dev/null || true)
  if [ -z "$SIM" ]; then echo "FEJL: Ingen iOS-simulator fundet."; exit 4; fi
  say "kører enhedstests på simulator ($SIM)"
  if xcodebuild "${COMMON[@]}" -destination "platform=iOS Simulator,id=$SIM" CODE_SIGNING_ALLOWED=NO test > build/logs/test.log 2>&1; then
    say "OK: Alle EVLedgerTests bestod"
    exit 0
  fi
  grep -E 'error:|Test Case .* failed|TEST FAILED' build/logs/test.log | head -25
  exit 5
fi

if [ "$UNSIGNED" = 1 ]; then
  say "bygger uden signering (generic iOS)"
  if xcodebuild "${COMMON[@]}" -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build > build/logs/build-unsigned.log 2>&1; then
    say "OK: build/DerivedData/Build/Products/Release-iphoneos/EVLedger.app (usigneret)"
    exit 0
  fi
  grep -E 'error:|BUILD FAILED' build/logs/build-unsigned.log | head -25
  echo "FEJL: bygningen fejlede (build/logs/build-unsigned.log)"
  exit 5
fi

# ---------- team-id ----------
TEAM="${EV_TEAM_ID:-}"
IDENT=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 '"Apple Development' || true)
if [ -z "$TEAM" ] && [ -n "$IDENT" ]; then
  HASH=$(echo "$IDENT" | awk '{print $2}')
  security find-certificate -a -c "Apple Development" -p > "$TMP/certs.pem" 2>/dev/null || true
  awk -v d="$TMP" '/BEGIN CERTIFICATE/{n++} n{print > (d "/c" n ".pem")}' "$TMP/certs.pem"
  for f in "$TMP"/c*.pem; do
    [ -f "$f" ] || continue
    fp=$(openssl x509 -in "$f" -noout -fingerprint -sha1 2>/dev/null | sed 's/.*=//; s/://g')
    if [ "$fp" = "$HASH" ]; then
      TEAM=$(openssl x509 -in "$f" -noout -subject 2>/dev/null | sed -En 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p')
      break
    fi
  done
fi
if [ -z "$TEAM" ]; then
  TEAM=$(defaults export com.apple.dt.Xcode - 2>/dev/null | plutil -extract IDEProvisioningTeamByIdentifier json -o - - 2>/dev/null \
    | /usr/bin/python3 -c 'import json,sys
d=json.load(sys.stdin); ts=[t for v in d.values() for t in (v if isinstance(v,list) else [v])]
print(next((t.get("teamID","") for t in ts if t.get("teamID")),""))' 2>/dev/null || true)
fi
if [ -z "$TEAM" ]; then
  echo "FEJL: Ingen Apple-konto i Xcode. Åbn Xcode → Indstillinger → Accounts → + → Apple ID."
  exit 3
fi
say "team: $TEAM"

# ---------- telefon / iPad ----------
xcrun devicectl list devices --json-output "$TMP/dev.json" >/dev/null 2>&1 || true
PICK=$(/usr/bin/python3 - "$TMP/dev.json" "$DEVICE" <<'PY'
import json, sys
try: devs = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception: devs = []
want = sys.argv[2].lower()
rows = []
for d in devs:
    hp, dp, cp = d.get("hardwareProperties", {}), d.get("deviceProperties", {}), d.get("connectionProperties", {})
    if hp.get("platform") not in ("iOS", "iPadOS") or hp.get("reality") == "simulated": continue
    name, udid = dp.get("name", "?"), hp.get("udid") or d.get("identifier", "")
    if want and want not in (name.lower(), udid.lower(), d.get("identifier", "").lower()): continue
    ok = cp.get("pairingState") == "paired" and cp.get("tunnelState") != "unavailable"
    rows.append((not ok, hp.get("deviceType") != "iPhone", cp.get("transportType") != "wired", name, udid,
                 cp.get("pairingState", "?"), cp.get("tunnelState", "?"), dp.get("developerModeStatus", "?")))
rows.sort()
if rows:
    r = rows[0]
    print(("OK" if not r[0] else "NO") + "\t" + r[4] + "\t" + r[3] + "\t" + "parring=%s forbindelse=%s udviklertilstand=%s" % r[5:8])
PY
)
STATE=$(echo "$PICK" | cut -f1); UDID=$(echo "$PICK" | cut -f2); NAME=$(echo "$PICK" | cut -f3); INFO=$(echo "$PICK" | cut -f4)
if [ "$STATE" != OK ]; then
  if [ -z "$PICK" ]; then
    echo "FEJL: Ingen parret iPhone/iPad fundet${DEVICE:+ ($DEVICE)}."
  else
    echo "FEJL: $NAME kan ikke nås lige nu ($INFO). Telefonen skal være tændt, låst op og på samme Wi-Fi (eller i kabel)."
  fi
  exit 2
fi
say "enhed: $NAME ($INFO)"

# ---------- byg og signér ----------
say "bygger og signerer (Release)"
if ! xcodebuild "${COMMON[@]}" -configuration Release -destination "platform=iOS,id=$UDID" \
     -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
     DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic build > build/logs/build.log 2>&1; then
  grep -E 'error:|BUILD FAILED' build/logs/build.log | sed -E 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/<konto>/g' | head -20
  echo "FEJL: bygning/signering fejlede (build/logs/build.log)"
  exit 5
fi
APP="build/DerivedData/Build/Products/Release-iphoneos/EVLedger.app"
rm -rf build/ipa && mkdir -p build/ipa/Payload && ditto "$APP" build/ipa/Payload/EVLedger.app && (cd build/ipa && zip -qry ../EVLedger.ipa Payload) && rm -rf build/ipa
EXP=$(security cms -D -i "$APP/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw -o - - 2>/dev/null || echo "?")
say "signeret: $APP (profil udløber $EXP) · build/EVLedger.ipa"

[ "$INSTALL" = 1 ] || exit 0

# ---------- installér ----------
say "installerer på $NAME"
if ! xcrun devicectl device install app --device "$UDID" "$APP" > build/logs/install.log 2>&1; then
  grep -iE 'error|fejl|locked|trust|developer mode' build/logs/install.log | head -8
  echo "FEJL: installationen fejlede (build/logs/install.log)."
  exit 6
fi
printf '%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M')" "$NAME" "$EXP" >> build/installs.tsv
say "OK: EV Ledger installeret på $NAME – virker til $EXP"
