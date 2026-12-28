#!/bin/sh
#######################################################################
# gitcopy.sh - Nextion Screen Support Script
# Downloads the TGIF-Network Nextion package from GitHub and installs it.
# Runs on Pi-Star 4 (dash) and Pi-Star 5 (BusyBox sh).
#
#   1. git clone into /home/pi-star/Nextion_Temp. Our package (NX4832K035-PS45):
#      the NEWEST TAG on main when TAGGED_ONLY=1, else the newest main ("Main" always).
#      Mitch's original and the other models: newest main, --depth 1.
#   2. build a new TGIFSpot that holds exactly the package (everything
#      except .git, .gitattributes, Scripts/, profiles/), then swap it in;
#      the old one is kept as /home/pi-star/TGIFSpot.prev
#   3. the user's files are carried over from the old TGIFSpot, never
#      overwritten: TGIFSpot/profiles (profiles.ini, profiles2.ini, wifiprofiles.ini,
#      wpa_supplicant.conf, pspass ... passwords) and ColorThemes.ini
#   4. the repo tag goes in TGIFSpot/tag.txt for checkfortft.sh
#   5. TGIFSpot is owned by pi-star (profiles/pspass: root only)
#   0. /home/pi-star/Scripts is first brought to the newest Scripts tag if it is
#      behind (as update.sh), then gitcopy starts again with the new gitcopy.sh
#   Nothing is written to /etc or /usr/local/etc, except on Pi-Star 4 the TFT is
#   also copied to NextionDriver's DataFilesPath (/usr/local/etc/), which is where
#   the screen's Flash button flashes it from. No rsync needed.
#   The 2.4" (NX3224K024-RD) keeps its original layout: its newest tag is laid over
#   /usr/local/etc/Nextion_Support (the user's files there stay), the TFT goes to
#   NextionDriver's DataFilesPath, and TGIFSpot is not touched. Pi-Star 4 only.
#
# Examples:
#   ./gitcopy.sh NX4832K035PS45 Tag       -> NX4832K035-PS45 newest tagged release (command line, verbose)
#   ./gitcopy.sh NX4832K035PS45 Main      -> NX4832K035-PS45 newest main (command line, verbose)
#   ./gitcopy.sh NX4832K035-Original      -> NX4832K035-KDO (Mitch EA7KDO original), silent; Pi-Star 4 only
#   ./gitcopy.sh NX4832K035 Upgrade       -> NX4832K035-PS45 (our current package; repo must be public), silent
#   ./gitcopy.sh NX4832K035 EA7KDO FF     -> NX4832K035-KDO, with feedback
#   ./gitcopy.sh NX4832K035-PS45 FF       -> NX4832K035-PS45 New for Pi5, with feedback
#   ./gitcopy.sh NX4832K035PS45 FF        -> same
#   ./gitcopy.sh NX4832K035-KDO-RD FF     -> NX4832K035-KDO-RD, with feedback
#
# Fixed & extended 2026
# VE3RD  plain sh, one folder (TGIFSpot), Pi-Star 4 and 5   2026-12-06
# VE3RD  cp instead of rsync (Pi-Star 5), TFT kept until copy ok   2026-12-12
# VE3RD  Original (NX4832K035-KDO) refused on Pi-Star 5   2026-12-12
# VE3RD  FF: git may ask for GitHub login (private repo)   2026-12-12
# VE3RD  TGIFSpot = exactly the package + profiles/ + ColorThemes.ini;
#        built beside, swapped in, old kept as TGIFSpot.prev   2026-12-12
# VE3RD  profiles2.ini (passwords) lives in TGIFSpot/profiles   2026-12-12
# VE3RD  Upgrade/Beta/PS45 install the newest tag, "Main" = newest main   2026-12-20
# VE3RD  TAGGED_ONLY=0 for now: Upgrade/Beta install the newest main   2026-12-20
# VE3RD  Pi-Star 4: TFT also to NextionDriver DataFilesPath (Flash button)   2026-12-20
# VE3RD  TAGGED_ONLY=1: release, Upgrade/Beta install the newest tag   2026-12-22
# VE3RD  command line: "Tag" = newest tag, "Main" = newest main, both verbose   2026-12-20
# VE3RD  Pi-Star 5: git missing -> sudo apk add git (slot update removes it)   2026-12-21
# VE3RD  Nextion_Temp keeps only the installed tag (old checkfortft shows it)   2026-12-24
# VE3RD  NX8048P070 Upgrade/-FRED = NX8048P070-Fred (7"), newest tag like PS45   2026-12-23
# VE3RD  NX8048K070 Upgrade/-FRED = NX8048K070-Fred (7" K), newest tag   2026-12-27
# VE3RD  Scripts behind the newest tag: updated first, then start again   2026-12-27
# VE3RD  NX3224K024 (2.4"): newest tag of -RD into /usr/local/etc/Nextion_Support,
#        original layout, Pi-Star 4 only   2026-12-28
#######################################################################

VALID_BASE_MODELS="NX3224K024 NX4832K035 NX8048K070 NX8048P070"

TEMP_DIR="/home/pi-star/Nextion_Temp"
SUPPORT_DIR="/home/pi-star/TGIFSpot"
LOG_FILE="/home/pi-star/gc.log"
USER_INI="ColorThemes.ini profiles.ini profiles2.ini wifiprofiles.ini wpa_supplicant.conf"
PRIVATE_DIR="$SUPPORT_DIR/profiles"     # user files with passwords: never copied to GitHub
PRIVATE_INI="profiles.ini profiles2.ini wifiprofiles.ini wpa_supplicant.conf"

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

# Pi-Star 4: the screen's Flash button makes NextionDriver flash the TFT from its
# DataFilesPath (/usr/local/etc/), so a copy of TFT $1 goes there.
# The one exception to "nothing in /usr/local/etc" for TGIFSpot packages.
# Pi-Star 5 has no NextionDriver (/etc/mmdvmhost is a folder there): nothing done.
nd_tft() {
    [ -f /etc/mmdvmhost ] || return 0
    ndpath=$(sed -n '/^\[NextionDriver\]/,/^\[/s/^DataFilesPath=//p' /etc/mmdvmhost | tr -d '\r')
    ndpath=${ndpath%/}
    [ -n "$ndpath" ] && [ -d "$ndpath" ] || return 0
    if sudo cp "$1" "$ndpath/$TFT_FILE.new" && sudo mv "$ndpath/$TFT_FILE.new" "$ndpath/$TFT_FILE"; then
        log "TFT copied to NextionDriver's $ndpath/"
    else
        sudo rm -f "$ndpath/$TFT_FILE.new"
        error_exit "cannot copy $TFT_FILE to $ndpath"
    fi
}

finish() {
    cron_svc start
    duration=$(( $(date +%s) - start ))
    if [ -n "$FEEDBACK" ]; then
        echo "Repo cloned: $repo"
        echo "Git tag/branch: $tag"
    fi
    printf "%s Ready to Flash!\r %s %s secs\n" "${BASE}${SUFFIX}" "$tag" "$duration"
    exit 0
}

usage() {
    cat <<EOF

Usage: $0 <screen> [EA7KDO|Beta|Upgrade|Main|Tag] [FF]

Examples:
  $0 NX4832K035PS45 Tag                -> NX4832K035-PS45 newest tagged release, verbose
  $0 NX4832K035PS45 Main               -> NX4832K035-PS45 newest main, verbose
  $0 NX4832K035 EA7KDO FF              -> default KDO + verbose
  $0 NX4832K035-Original EA7KDO FF     -> default KDO (stable/original) + verbose
  $0 NX4832K035 Beta                   -> NX4832K035-PS45 (our package, newest tag), silent
  $0 NX4832K035 Main FF                -> NX4832K035-PS45 newest main (untagged work), verbose
  $0 NX4832K035-KDO-RD FF              -> KDO-RD + verbose
  $0 NX4832K035-PS45 FF              -> New for Pi5 + verbose
  $0 NX3224K024 VE3RD FF               -> NX3224K024-RD newest tag into
                                          /usr/local/etc/Nextion_Support + verbose (Pi-Star 4)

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
                *PS45*)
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
            # Screen button "Upgrade" (or -FRED): Fred's 7" K package (the 7" P made K)
            if [ "$3" = "Upgrade" ] || [ "${2#*FRED}" != "$2" ]; then
                echo "${REPO_BASE}/NX8048K070-Fred"
            else
                echo "${REPO_BASE}/NX8048K070-KDO-Beta"
            fi ;;
        NX8048P070)
            # Screen button "Upgrade" (or -FRED): Fred's 7" package, the 3.5" scaled up
            if [ "$3" = "Upgrade" ] || [ "${2#*FRED}" != "$2" ]; then
                echo "${REPO_BASE}/NX8048P070-Fred"
            else
                echo "${REPO_BASE}/NX8048P070-KDO-Beta"
            fi ;;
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

# TAGGED_ONLY: 1 = Upgrade/Beta install the newest tag (release),
#              0 = Upgrade/Beta install the newest main (development)
TAGGED_ONLY=1

USE_MAIN=""
case "$(upper "$2")" in
    BETA|UPGRADE) RELEASE_FLAG="Upgrade"; [ "$TAGGED_ONLY" = 1 ] || USE_MAIN=1 ;;   # screen buttons
    MAIN) RELEASE_FLAG="Upgrade"; USE_MAIN=1; FEEDBACK=1 ;;   # command line: newest main (untagged work included)
    TAG)  RELEASE_FLAG="Upgrade"; USE_MAIN="";  FEEDBACK=1 ;;   # command line: newest tagged release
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

# a new log, except when started again after a Scripts update (that is in it)
if [ -n "$GC_SCRIPTS_CHECKED" ]; then
    log "Started again for ${BASE}${SUFFIX}"
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') Started for ${BASE}${SUFFIX}" > "$LOG_FILE"
fi
log "Starting: ${BASE}${SUFFIX} | TFT: $TFT_FILE | Release: ${RELEASE_FLAG:-no} | Feedback: ${FEEDBACK:-off}"

[ -n "$FEEDBACK" ] || exec 2>/dev/null

# Pi-Star 4 runs read-only; Pi-Star 5 is already read-write
sudo mount -o remount,rw / 2>/dev/null
cron_svc stop

repo=$(get_repo_url "$BASE" "$SUFFIX" "$RELEASE_FLAG")
[ -z "$repo" ] && error_exit "Could not determine repo URL"

# Mitch's original package is bash and uses /usr/local/etc/Nextion_Support:
# Pi-Star 4 only. Pi-Star 5: /etc/mmdvmhost is a folder, pistar-mcp present.
if [ "${repo##*/}" = "NX4832K035-KDO" ] && { [ -d /etc/mmdvmhost ] || [ -x /usr/bin/pistar-mcp ]; }; then
    error_exit "Original package is for Pi-Star 4 only"
fi
# The 2.4" package: bash scripts in /usr/local/etc/Nextion_Support, flashed by
# NextionDriver. Pi-Star 4 only, as the original.
if [ "$BASE" = "NX3224K024" ] && { [ -d /etc/mmdvmhost ] || [ -x /usr/bin/pistar-mcp ]; }; then
    error_exit "The 2.4\" package is for Pi-Star 4 only"
fi

# Pi-Star 5: git is not in the base system, and a system update (slot switch)
# removes it again. Install it when missing.
if ! command -v git >/dev/null 2>&1; then
    if [ -x /sbin/apk ] && { [ -d /etc/mmdvmhost ] || [ -x /usr/bin/pistar-mcp ]; }; then
        log "git not installed: sudo apk add git"
        [ -n "$FEEDBACK" ] && echo "git not installed, installing it (apk add git) ..."
        sudo /sbin/apk add -q git >/dev/null 2>&1 || error_exit "git not installed and apk add git failed"
        command -v git >/dev/null 2>&1 || error_exit "git not installed and apk add git failed"
        log "git installed: $(git --version)"
    else
        error_exit "git not installed"
    fi
fi

# Scripts out of date (a new screen, an old Scripts): bring it to the newest
# Scripts tag first, as update.sh does, then start again with the new gitcopy.sh.
# Never stops the screen install: on any problem it carries on with what is there.
# Not on the machine Scripts is posted from (PrepareScripts.sh), not with hand changes.
SCRIPTS_DIR=/home/pi-star/Scripts
sg() {
    if [ "$(id -u)" = "0" ]; then
        sudo -u pi-star -H GIT_TERMINAL_PROMPT=0 git -C "$SCRIPTS_DIR" "$@"
    else
        GIT_TERMINAL_PROMPT=0 git -C "$SCRIPTS_DIR" "$@"
    fi
}
if [ -z "$GC_SCRIPTS_CHECKED" ] && [ -d "$SCRIPTS_DIR/.git" ] && [ ! -f /home/pi-star/PrepareScripts.sh ]; then
    sudo chown -R pi-star:pi-star "$SCRIPTS_DIR" 2>/dev/null
    have=$(sg describe --tags --always 2>/dev/null)
    if [ -n "$(sg status --porcelain --untracked-files=no 2>/dev/null)" ]; then
        log "Scripts ($have) has changes made by hand: not updated"
    elif ! timeout 60 sudo -u pi-star -H GIT_TERMINAL_PROMPT=0 git -C "$SCRIPTS_DIR" fetch -q --tags --force origin 2>/dev/null; then
        log "Scripts ($have): could not check for a newer one, carrying on"
    else
        newest=$(sg describe --tags --abbrev=0 origin/main 2>/dev/null)
        if [ -z "$newest" ]; then
            log "Scripts ($have): no tagged release found, carrying on"
        elif sg merge-base --is-ancestor "refs/tags/$newest" HEAD 2>/dev/null; then
            log "Scripts up to date ($have)"
        elif sg checkout -q --detach "refs/tags/$newest" 2>/dev/null; then
            log "Scripts updated: $have -> $newest"
            [ -n "$FEEDBACK" ] && echo "Scripts updated: $have -> $newest"
            sudo chmod +x "$SCRIPTS_DIR"/*.sh 2>/dev/null
            # start again with the new gitcopy.sh, if that is the one running
            if [ "$(readlink -f "$0")" = "$SCRIPTS_DIR/gitcopy.sh" ] && [ -f "$SCRIPTS_DIR/gitcopy.sh" ]; then
                log "Starting again with the new gitcopy.sh"
                GC_SCRIPTS_CHECKED=1
                export GC_SCRIPTS_CHECKED
                exec sh "$SCRIPTS_DIR/gitcopy.sh" "$@"
            fi
        else
            log "Scripts ($have): update to $newest failed, carrying on"
        fi
    fi
fi

sudo rm -rf "$TEMP_DIR" && log "Cleaned $TEMP_DIR"
log "Cloning: $repo"
# FF (command line): git may ask for a GitHub username and token (private repo).
# From the screen: never ask, just fail.
if [ -n "$FEEDBACK" ]; then prompt=1; else prompt=0; fi
g() { sudo git -c safe.directory="$TEMP_DIR" -C "$TEMP_DIR" "$@"; }

case "${repo##*/}" in NX4832K035-PS45|NX8048P070-Fred|NX8048K070-Fred|NX3224K024-RD) ours=1 ;; *) ours="" ;; esac
if [ -n "$ours" ] && [ -z "$USE_MAIN" ]; then
    # Our package: only a tagged release is meant for users (agreed with WB3IHY).
    # History without file contents (small), then the newest tag on main is checked out.
    sudo GIT_TERMINAL_PROMPT=$prompt git clone -q --filter=blob:none --no-checkout "$repo" "$TEMP_DIR" || error_exit "Download failed: ${repo##*/}"
    tag=$(g describe --tags --abbrev=0 HEAD 2>/dev/null)
    [ -n "$tag" ] || error_exit "No tagged release in ${repo##*/}"
    g checkout -q --detach "refs/tags/$tag" || error_exit "Download failed: ${repo##*/} $tag"
    log "Newest tag: $tag"
    # Mitch's older checkfortft.sh (old screens on Pi-Star 4) shows "git tag" of
    # Nextion_Temp as the Repo Tag: keep only the installed tag there
    g tag -l | grep -vxF "$tag" | while read -r t; do g tag -d "$t" >/dev/null; done
else
    # Mitch's original and the other models as before; "Main": the newest main of ours
    sudo GIT_TERMINAL_PROMPT=$prompt git clone -q --depth 1 "$repo" "$TEMP_DIR" || error_exit "Download failed: ${repo##*/}"
    # Tag of the downloaded commit, else the commit id
    tag=$(g describe --tags --always 2>/dev/null)
    [ -n "$USE_MAIN" ] && tag="main-$tag"
fi
[ -n "$tag" ] || tag="unknown"

[ -f "$TEMP_DIR/$TFT_FILE" ] || error_exit "TFT file missing: $TFT_FILE"
log "TFT found: $TFT_FILE"

sudo chmod +x "$TEMP_DIR"/*.sh 2>/dev/null

# The 2.4": its original layout. The package is laid over Nextion_Support, so the
# user's own files there (profiles.txt, user.csv ...) stay. TGIFSpot is not touched.
if [ "$BASE" = "NX3224K024" ]; then
    ND_SUPPORT=/usr/local/etc/Nextion_Support
    sudo mkdir -p "$ND_SUPPORT" || error_exit "cannot make $ND_SUPPORT"
    for p in "$TEMP_DIR"/* "$TEMP_DIR"/.[!.]*; do
        [ -e "$p" ] || continue
        n="${p##*/}"
        case "$n" in .git|.gitattributes|"$TFT_FILE") continue ;; esac
        sudo cp -R "$p" "$ND_SUPPORT/" || error_exit "copy to $ND_SUPPORT failed"
    done
    sudo chmod +x "$ND_SUPPORT"/*.sh 2>/dev/null
    echo "$tag" | sudo tee "$ND_SUPPORT/tag.txt" >/dev/null
    log "Installed in $ND_SUPPORT, tag $tag"
    nd_tft "$TEMP_DIR/$TFT_FILE"
    # the Flash page's Copy button copies /home/pi-star/NX3224K024.tft to
    # /usr/local/etc: the same TFT there, so any order of the buttons works
    if sudo cp "$TEMP_DIR/$TFT_FILE" "/home/pi-star/$TFT_FILE.new" && sudo mv "/home/pi-star/$TFT_FILE.new" "/home/pi-star/$TFT_FILE"; then
        sudo chown pi-star:pi-star "/home/pi-star/$TFT_FILE" 2>/dev/null
        log "TFT copied to /home/pi-star/ (Copy button)"
    else
        sudo rm -f "/home/pi-star/$TFT_FILE.new"
        error_exit "cannot copy $TFT_FILE to /home/pi-star"
    fi
    finish
fi

# The new TGIFSpot is built beside the old one and only swapped in when
# complete: it holds exactly the package, plus the user's profiles/ and
# settings files from the old TGIFSpot. Anything else left in the old one
# (old packages, other models' TFTs) is gone; the old one is kept as .prev.
NEW="$SUPPORT_DIR.new"
PREV="$SUPPORT_DIR.prev"
NEW_PRIV="$NEW/profiles"
sudo rm -rf "$NEW"
sudo mkdir -p "$NEW_PRIV" || error_exit "cannot make $NEW"

# The package: everything except .git, .gitattributes, profiles/, Scripts/
# and the user's settings files. Plain cp: Pi-Star 5 has no rsync.
for p in "$TEMP_DIR"/* "$TEMP_DIR"/.[!.]*; do
    [ -e "$p" ] || continue
    n="${p##*/}"
    case "$n" in .git|.gitattributes|profiles|Scripts) continue ;; esac
    case " $USER_INI " in *" $n "*) continue ;; esac
    sudo cp -R "$p" "$NEW/" || { sudo rm -rf "$NEW"; error_exit "copy to $NEW failed"; }
done

# The user's own files from the old TGIFSpot
if [ -d "$PRIVATE_DIR" ]; then
    sudo cp -Rp "$PRIVATE_DIR/." "$NEW_PRIV/" || { sudo rm -rf "$NEW"; error_exit "copy of $PRIVATE_DIR failed"; }
fi

for f in $USER_INI; do
    # files holding passwords live in TGIFSpot/profiles, which is never published
    case " $PRIVATE_INI " in
        *" $f "*) dst="$NEW_PRIV/$f" ;;
        *)        dst="$NEW/$f" ;;
    esac
    if [ -f "$dst" ]; then
        [ -n "$FEEDBACK" ] && echo "$f already in TGIFSpot${dst#$NEW} - kept"
        dst=""
    elif [ -f "$SUPPORT_DIR/$f" ]; then
        # the user's copy in the old TGIFSpot itself (password files go into profiles)
        sudo cp -p "$SUPPORT_DIR/$f" "$dst"
        [ -n "$FEEDBACK" ] && echo "$f kept from the old TGIFSpot"
    elif [ -f "/etc/$f" ]; then
        # Pi-Star 4 upgrade: bring the user's old settings across (read only)
        sudo cp "/etc/$f" "$dst"
        [ -n "$FEEDBACK" ] && echo "$f moved over from /etc"
    elif [ -f "$TEMP_DIR/$f" ]; then
        sudo cp "$TEMP_DIR/$f" "$dst"
        [ -n "$FEEDBACK" ] && echo "$f installed from the package"
    fi
done

echo "$tag" | sudo tee "$NEW/tag.txt" >/dev/null

# TGIFSpot belongs to pi-star (edited there, published from there);
# pspass stays root only
sudo chown -R pi-star:pi-star "$NEW"
[ -f "$NEW_PRIV/pspass" ] && sudo chown root:root "$NEW_PRIV/pspass" && sudo chmod 600 "$NEW_PRIV/pspass"

# Swap: old TGIFSpot -> TGIFSpot.prev (one generation kept), new -> TGIFSpot
sudo rm -rf "$PREV"
if [ -d "$SUPPORT_DIR" ]; then
    sudo mv "$SUPPORT_DIR" "$PREV" || { sudo rm -rf "$NEW"; error_exit "cannot move old $SUPPORT_DIR aside"; }
fi
sudo mv "$NEW" "$SUPPORT_DIR" || { sudo mv "$PREV" "$SUPPORT_DIR"; error_exit "cannot install new $SUPPORT_DIR"; }
log "Installed in $SUPPORT_DIR, tag $tag (previous one: $PREV)"

# Pi-Star 4: a copy of the TFT for NextionDriver (the Flash button)
nd_tft "$SUPPORT_DIR/$TFT_FILE"

# 7" screens: NextionDriver 1.27. Pi-Star 4 only (Pi-Star 5 has no NextionDriver)
if [ "${BASE#NX8048}" != "$BASE" ] && [ -f /etc/mmdvmhost ] && [ -x /home/pi-star/Scripts/installND127.sh ]; then
    log "Installing NextionDriver v1.27"
    sudo /home/pi-star/Scripts/installND127.sh 2>/dev/null
    [ -n "$FEEDBACK" ] && echo "Installed NextionDriver Version 1.27"
fi

# Pi-Star 4: MMDVMHost waits for NextionDriver at boot, else after the flash's
# restart it can start first and miss the screen. Kept across reboots; output to the log.
if [ -f /etc/mmdvmhost ] && [ -f "$SUPPORT_DIR/startorder.sh" ]; then
    if sudo sh "$SUPPORT_DIR/startorder.sh" >>"$LOG_FILE" 2>&1; then
        log "Start order set: MMDVMHost after NextionDriver"
    else
        log "startorder.sh failed (see above); the screen still works"
    fi
fi

finish
