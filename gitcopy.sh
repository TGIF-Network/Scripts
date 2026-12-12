#!/bin/sh
#######################################################################
# gitcopy.sh - Nextion Screen Support Script
# Downloads the TGIF-Network Nextion package from GitHub and installs it.
# Runs on Pi-Star 4 (dash) and Pi-Star 5 (BusyBox sh).
#
#   1. git clone --depth 1 into /home/pi-star/Nextion_Temp
#   2. copy everything except .git into /home/pi-star/TGIFSpot
#      (scripts, the TFT, the rest of the package)
#   3. ColorThemes.ini, profiles.ini, wifiprofiles.ini hold the user's
#      settings: copied only if TGIFSpot has none, never overwritten.
#      profiles.ini, wifiprofiles.ini, wpa_supplicant.conf (passwords)
#      live in TGIFSpot/profiles
#   4. the repo tag goes in TGIFSpot/tag.txt for checkfortft.sh
#   Nothing is written to /etc or /usr/local/etc.
#
# Examples:
#   ./gitcopy.sh NX4832K035-Original      -> NX4832K035-KDO (Mitch EA7KDO original), silent
#   ./gitcopy.sh NX4832K035 Upgrade       -> NX4832K035-PS45 (our current package; repo must be public), silent
#   ./gitcopy.sh NX4832K035 EA7KDO FF     -> NX4832K035-KDO, with feedback
#   ./gitcopy.sh NX4832K035-KDO-RD FF     -> NX4832K035-KDO-RD, with feedback
#
# Fixed & extended 2026
# VE3RD  plain sh, one folder (TGIFSpot), Pi-Star 4 and 5   2026-12-06
#######################################################################

VALID_BASE_MODELS="NX3224K024 NX4832K035 NX8048K070 NX8048P070"

TEMP_DIR="/home/pi-star/Nextion_Temp"
SUPPORT_DIR="/home/pi-star/TGIFSpot"
LOG_FILE="/home/pi-star/gc.log"
USER_INI="ColorThemes.ini profiles.ini wifiprofiles.ini wpa_supplicant.conf"
PRIVATE_DIR="$SUPPORT_DIR/profiles"     # user files with passwords: never copied to GitHub
PRIVATE_INI="profiles.ini wifiprofiles.ini wpa_supplicant.conf"

REPO_BASE="https://github.com/TGIF-Network"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG_FILE"; }

error_exit() {
    # stdout, so the screen gets the reason (stderr is off when run from the screen)
    echo "ERROR: $*" | tee -a "$LOG_FILE"
    cron_svc start
    exit 1
}

# Start or stop cron: systemctl on Pi-Star 4, OpenRC on Pi-Star 5
cron_svc() {
    if command -v systemctl >/dev/null 2>&1; then
        sudo systemctl "$1" cron.service 2>/dev/null
    elif [ -x /sbin/rc-service ]; then
        sudo /sbin/rc-service crond "$1" >/dev/null 2>&1
    fi
}

usage() {
    cat <<EOF

Usage: $0 <screen> [EA7KDO|Beta|Upgrade] [FF]

Examples:
  $0 NX4832K035 EA7KDO FF              -> default KDO + verbose
  $0 NX4832K035-Original EA7KDO FF     -> default KDO (stable/original) + verbose
  $0 NX4832K035 Beta                   -> NX4832K035-PS45 (our package), silent
  $0 NX4832K035-KDO-RD FF              -> KDO-RD + verbose
  $0 NX3224K024 VE3RD FF               -> NX3224K024-RD + verbose

Valid base models: $VALID_BASE_MODELS

EOF
    exit 1
}

upper() { echo "$1" | tr '[:lower:]' '[:upper:]'; }

# Sets BASE and SUFFIX from the first argument
normalize_screen() {
    input=$(upper "$1" | tr -d '[:space:]')
    BASE=""
    SUFFIX=""
    for b in $VALID_BASE_MODELS; do
        case "$input" in
            "$b"*) BASE="$b"; SUFFIX="${input#"$b"}"; break ;;
        esac
    done
    [ -z "$BASE" ] && error_exit "Invalid screen model: $1"
}

get_repo_url() {
    case "$1" in
        NX3224K024)
            echo "${REPO_BASE}/NX3224K024-RD" ;;
        NX4832K035)
            case "$2" in
                *-KDO-RD*|*-RD*)
                    echo "${REPO_BASE}/NX4832K035-KDO-RD" ;;
                *-BETA*)
                    echo "${REPO_BASE}/NX4832K035-PS45" ;;
                *)
                    if [ "$3" = "Upgrade" ]; then
                        # Screen button "Upgrade": our current package
                        echo "${REPO_BASE}/NX4832K035-PS45"
                    else
                        # Screen button "-Original": Mitch EA7KDO's original package
                        echo "${REPO_BASE}/NX4832K035-KDO"
                    fi ;;
            esac ;;
        NX8048K070)
            echo "${REPO_BASE}/NX8048K070-KDO-Beta" ;;
        NX8048P070)
            echo "${REPO_BASE}/NX8048P070-KDO-Beta" ;;
        *)
            error_exit "No repo defined for model: $1" ;;
    esac
}

# ────────────────────────────────────────────────
# Parse arguments
# ────────────────────────────────────────────────
[ -z "$1" ] && usage

normalize_screen "$1"

RELEASE_FLAG=""
FEEDBACK=""

case "$(upper "$2")" in
    BETA|UPGRADE) RELEASE_FLAG="Upgrade" ;;
esac

# Feedback if third arg, or second arg present and not beta/upgrade
if [ -n "$3" ] || { [ -n "$2" ] && [ "$RELEASE_FLAG" != "Upgrade" ]; }; then
    FEEDBACK=1
fi

TFT_FILE="${BASE}.tft"

# ────────────────────────────────────────────────
# Main execution
# ────────────────────────────────────────────────
start=$(date +%s)

echo "$(date '+%Y-%m-%d %H:%M:%S') Started for ${BASE}${SUFFIX}" > "$LOG_FILE"
log "Starting: ${BASE}${SUFFIX} | TFT: $TFT_FILE | Release: ${RELEASE_FLAG:-no} | Feedback: ${FEEDBACK:-off}"

[ -n "$FEEDBACK" ] || exec 2>/dev/null

# Pi-Star 4 runs read-only; Pi-Star 5 is already read-write
sudo mount -o remount,rw / 2>/dev/null
cron_svc stop

repo=$(get_repo_url "$BASE" "$SUFFIX" "$RELEASE_FLAG")
[ -z "$repo" ] && error_exit "Could not determine repo URL"

sudo rm -rf "$TEMP_DIR" && log "Cleaned $TEMP_DIR"
log "Cloning: $repo"
sudo GIT_TERMINAL_PROMPT=0 git clone -q --depth 1 "$repo" "$TEMP_DIR" || error_exit "Download failed: ${repo##*/}"

[ -f "$TEMP_DIR/$TFT_FILE" ] || error_exit "TFT file missing: $TFT_FILE"
log "TFT found: $TFT_FILE"

# Tag of the downloaded commit, else the commit id
tag=$(sudo git -c safe.directory="$TEMP_DIR" -C "$TEMP_DIR" describe --tags --always 2>/dev/null)
[ -n "$tag" ] || tag="unknown"

sudo mkdir -p "$SUPPORT_DIR"
sudo rm -f "$SUPPORT_DIR"/*.tft
sudo chmod +x "$TEMP_DIR"/*.sh 2>/dev/null

# Everything except .git and the user's settings files
excl="--exclude=.git"
for f in $USER_INI; do excl="$excl --exclude=$f"; done
sudo rsync -qr $excl "$TEMP_DIR/" "$SUPPORT_DIR/" || error_exit "copy to $SUPPORT_DIR failed"

sudo mkdir -p "$PRIVATE_DIR"

for f in $USER_INI; do
    # files holding passwords live in TGIFSpot/profiles, which is never published
    case " $PRIVATE_INI " in
        *" $f "*) dst="$PRIVATE_DIR/$f" ;;
        *)        dst="$SUPPORT_DIR/$f" ;;
    esac
    if [ -f "$dst" ]; then
        [ -n "$FEEDBACK" ] && echo "$f already in ${dst%/*} - kept"
    elif [ "$dst" != "$SUPPORT_DIR/$f" ] && [ -f "$SUPPORT_DIR/$f" ]; then
        # it used to sit in TGIFSpot itself: move it into profiles
        sudo mv "$SUPPORT_DIR/$f" "$dst"
        [ -n "$FEEDBACK" ] && echo "$f moved into $PRIVATE_DIR"
    elif [ -f "/etc/$f" ]; then
        # Pi-Star 4 upgrade: bring the user's old settings across (read only)
        sudo cp "/etc/$f" "$dst"
        [ -n "$FEEDBACK" ] && echo "$f moved over from /etc"
    elif [ -f "$TEMP_DIR/$f" ]; then
        sudo cp "$TEMP_DIR/$f" "$dst"
        [ -n "$FEEDBACK" ] && echo "$f installed from the package"
    fi
    # no copy left in TGIFSpot itself, so publishing TGIFSpot/* can't take it along
    [ "$dst" != "$SUPPORT_DIR/$f" ] && [ -f "$dst" ] && sudo rm -f "$SUPPORT_DIR/$f"
done

echo "$tag" | sudo tee "$SUPPORT_DIR/tag.txt" >/dev/null
log "Installed in $SUPPORT_DIR, tag $tag"

if [ "${BASE#NX8048}" != "$BASE" ] && [ -x /home/pi-star/Scripts/installND127.sh ]; then
    log "Installing NextionDriver v1.27"
    sudo /home/pi-star/Scripts/installND127.sh 2>/dev/null
    [ -n "$FEEDBACK" ] && echo "Installed NextionDriver Version 1.27"
fi

cron_svc start

duration=$(( $(date +%s) - start ))

if [ -n "$FEEDBACK" ]; then
    echo "Repo cloned: $repo"
    echo "Git tag/branch: $tag"
fi

printf "%s Ready to Flash!\r %s %s secs\n" "${BASE}${SUFFIX}" "$tag" "$duration"
exit 0
