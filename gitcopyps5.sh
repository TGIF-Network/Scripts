#!/bin/sh
#######################################################################
# gitcopy.sh - Nextion Screen Support Script (POSIX sh, busybox-safe)
# Downloads EA7KDO / TGIF-Network Nextion files from GitHub
# Supports: NX3224K024, NX4832K035 (KDO/KDO-Beta/KDO-RD/Original/PS4_5),
#           NX8048K070, NX8048P070
#
# Clones the repo into NextionTemp, then copies ONLY the files sitting
# directly in NextionTemp (no .git, no subfolders, no dotfiles) plus the
# screen .tft into TGIFSpot. Flashing is done by flashP5.sh.
#
# Examples:
#   ./gitcopy.sh NX4832K035 EA7KDO FF          -> default -KDO + verbose
#   ./gitcopy.sh NX4832K035-Original EA7KDO FF -> stable -KDO + verbose
#   ./gitcopy.sh NX4832K035-KDO-RD FF          -> RD variant + verbose
#   ./gitcopy.sh NX4832K035-PS4_5 FF           -> PS5 variant + verbose
#   ./gitcopy.sh NX4832K035 Beta               -> -KDO-Beta, silent
#   ./gitcopy.sh NX3224K024                    -> -RD, silent
#######################################################################

sudo apk add git

VALID_BASE_MODELS="NX3224K024 NX4832K035 NX8048K070 NX8048P070"

TEMP_DIR="/home/pi-star/NextionTemp"
TFT_DIR="/home/pi-star/TGIFSpot"
SUPPORT_DIR="/home/pi-star/TGIFSpot"
LOG_FILE="/home/pi-star/gc.log"

REPO_BASE="https://github.com/TGIF-Network"

# Use sudo only when not already root (Alpine may have no sudo)
if [ "$(id -u)" = 0 ]; then SUDO=""; else SUDO="sudo"; fi

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG_FILE"; }

error_exit() {
    echo "ERROR: $*" | tee -a "$LOG_FILE" >&2
    exit 1
}

upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]' | tr -d '[:space:]'; }

# Start/stop cron on either OpenRC or systemd, silently
cron_ctl() {
    if command -v rc-service >/dev/null 2>&1; then
        $SUDO rc-service crond "$1" >/dev/null 2>&1
    elif command -v systemctl >/dev/null 2>&1; then
        $SUDO systemctl "$1" cron.service >/dev/null 2>&1
    fi
}

clean_dirs() {
    $SUDO rm -rf "$TEMP_DIR" 2>/dev/null && log "Cleaned $TEMP_DIR"
    $SUDO rm -f "$TFT_DIR"/*.tft >/dev/null 2>&1 && log "Removed old .tft files"
}

usage() {
    cat <<EOF

Usage: $0 <screen> [EA7KDO|Beta|Upgrade] [FF]

Examples:
  $0 NX4832K035 EA7KDO FF              -> default KDO + verbose
  $0 NX4832K035-Original EA7KDO FF     -> default KDO (stable/original) + verbose
  $0 NX4832K035 Beta                   -> KDO-Beta, silent
  $0 NX4832K035-KDO-RD FF              -> KDO-RD + verbose
  $0 NX4832K035-PS4_5 FF               -> PS5 + verbose
  $0 NX3224K024 VE3RD FF               -> NX3224K024-RD + verbose

Valid base models: $VALID_BASE_MODELS

EOF
    exit 1
}

# ────────────────────────────────────────────────
# Parse arguments
# ────────────────────────────────────────────────
[ -z "$1" ] && usage

INPUT=$(upper "$1")
BASE=""
SUFFIX=""
for b in $VALID_BASE_MODELS; do
    case "$INPUT" in
        "$b"*) BASE="$b"; SUFFIX="${INPUT#"$b"}"; break ;;
    esac
done
[ -z "$BASE" ] && error_exit "Invalid screen model: $1"

RELEASE_FLAG=""
FEEDBACK=""

if [ -n "$2" ]; then
    case "$(upper "$2")" in
        BETA|UPGRADE) RELEASE_FLAG="Upgrade" ;;
        *) ;;   # EA7KDO or other -> ignored for release
    esac
fi

# Feedback if third arg, or second arg present and not beta/upgrade
if [ -n "$3" ] || { [ -n "$2" ] && [ "$RELEASE_FLAG" != "Upgrade" ]; }; then
    FEEDBACK=1
fi

# ────────────────────────────────────────────────
# Pick the repo
# ────────────────────────────────────────────────
REPO=""
case "$BASE" in
    NX3224K024)
        REPO="${REPO_BASE}/NX3224K024-RD"
        ;;
    NX4832K035)
        case "$SUFFIX" in
            *-KDO-RD*|*-RD*) REPO="${REPO_BASE}/NX4832K035-KDO-RD" ;;
            *-PS4_5*)        REPO="${REPO_BASE}/NX4832K035-PS5" ;;
            *-BETA*)         REPO="${REPO_BASE}/NX4832K035-KDO-Beta" ;;
            *)  # -Original and default both map to stable KDO
                if [ "$RELEASE_FLAG" = "Upgrade" ]; then
                    REPO="${REPO_BASE}/NX4832K035-KDO-Beta"
                else
                    REPO="${REPO_BASE}/NX4832K035-KDO"
                fi
                ;;
        esac
        ;;
    NX8048K070) REPO="${REPO_BASE}/NX8048K070-KDO-Beta" ;;
    NX8048P070) REPO="${REPO_BASE}/NX8048P070-KDO-Beta" ;;
esac
[ -z "$REPO" ] && error_exit "Could not determine repo URL for $BASE"

TFT_FILE="${BASE}.tft"
NAME="${BASE}${SUFFIX:+-$SUFFIX}"

log "Starting: $NAME | TFT: $TFT_FILE | Release: ${RELEASE_FLAG:-no} | Feedback: ${FEEDBACK:-off}"

# ────────────────────────────────────────────────
# Main
# ────────────────────────────────────────────────
START=$(date +%s)

echo "$(date '+%Y-%m-%d %H:%M:%S') Started for $NAME" > "$LOG_FILE"

[ -n "$FEEDBACK" ] || exec 2>/dev/null

command -v git >/dev/null 2>&1 || error_exit "git is not installed"

$SUDO mount -o remount,rw / || error_exit "remount rw failed"
cron_ctl stop

clean_dirs

log "Cloning: $REPO"
$SUDO git clone --depth 1 "$REPO" "$TEMP_DIR" || error_exit "git clone failed -> $REPO"

[ -f "$TEMP_DIR/$TFT_FILE" ] || error_exit "TFT file missing: $TFT_FILE"
log "TFT found: $TFT_FILE"

$SUDO mkdir -p "$SUPPORT_DIR" "$TFT_DIR"
$SUDO chmod +x "$TEMP_DIR"/*.sh 2>/dev/null

# Only files directly in NextionTemp (no subfolders, no .git, no dotfiles)
$SUDO find "$TEMP_DIR" -maxdepth 1 -type f \
    ! -name '.*' ! -name '*.tft' \
    ! -name 'ColorThemes.ini' ! -name 'profiles.ini' ! -name 'wifiprofiles.ini' \
    -exec cp -f {} "$SUPPORT_DIR/" \; || error_exit "copy support files failed"

# The screen file goes to TGIFSpot too
$SUDO cp -f "$TEMP_DIR/$TFT_FILE" "$TFT_DIR/" || error_exit "copy TFT failed"
log "Copied $TFT_FILE to $TFT_DIR"

case "$BASE" in
    NX8048*)
        log "Installing NextionDriver v1.27"
        $SUDO /home/pi-star/Scripts/installND127.sh 2>/dev/null
        [ -n "$FEEDBACK" ] && echo "Installed NextionDriver Version 1.27"
        ;;
esac

cron_ctl start

DURATION=$(( $(date +%s) - START ))
TAG=$($SUDO git -C "$TEMP_DIR" describe --tags --always 2>/dev/null || echo "unknown")

if [ -n "$FEEDBACK" ]; then
    echo "Repo cloned: $REPO"
    echo "Git tag/branch: $TAG"
fi

printf '%s Ready to Flash!  %s  %d secs\n' "$NAME" "$TAG" "$DURATION"
exit 0
