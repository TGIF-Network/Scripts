#!/bin/sh
####################################################################
#  tgif-install.sh: install the TGIFSpot screen package, or bring  #
#  an old one up to date, in one go. Pi-Star 3, 4 and 5.           #
#                                                                  #
#  Log in with ssh and type this ONE line:                         #
#    cd /tmp && wget -q https://raw.githubusercontent.com/TGIF-Network/Scripts/main/tgif-install.sh && sudo sh tgif-install.sh
#                                                                  #
#  7" screen:  ... && sudo sh tgif-install.sh NX8048P070           #
#  7" K screen: ... && sudo sh tgif-install.sh NX8048K070          #
#  2.4" screen: ... && sudo sh tgif-install.sh NX3224K024          #
#    (Pi-Star 4 only; its original layout: step 5 is              #
#    gitcopy.sh NX3224K024 into /usr/local/etc/Nextion_Support)    #
#                                                                  #
#  What it does:                                                   #
#   1. /home/pi-star/Scripts = the newest Scripts release (also    #
#      when it came from EA7KDO or is old; changes made to those   #
#      scripts by hand are put aside with git stash, not lost)     #
#   2. Pi-Star 5: asks "Install the NetLock gateway now? (y/n)"    #
#      (optional, default n; shows the DMR network on the screen's #
#      top line; netlock-setup.sh install asks its own questions)  #
#   3. Pi-Star 5: WB3IHY's screen support (netlock-setup.sh screen)#
#   4. WB3IHY's screen loader, and a test of the screen that       #
#      changes nothing (netlock-setup.sh screen-probe)             #
#   5. the newest screen package into /home/pi-star/TGIFSpot       #
#      (gitcopy.sh ... Upgrade; your profiles and colours are kept)#
#      Pi-Star 3/4: gitcopy.sh also makes MMDVMHost wait for       #
#      NextionDriver at boot (TGIFSpot/startorder.sh)              #
#   6. asks "Load it now? (y/n)" and loads the new screen; the     #
#      hotspot restarts by itself when it is done                  #
#  It stops at the first step that fails, and says why.            #
#  VE3RD 2026-12-24 (WB3IHY's loader and screen support)           #
#  VE3RD 2026-12-28 2.4" NX3224K024 (Pi-Star 4, Nextion_Support)   #
####################################################################
set -u
MODEL=${1:-NX4832K035}
H=/home/pi-star
S=$H/Scripts
T=$H/TGIFSpot
REPO=https://github.com/TGIF-Network/Scripts
NLURL=https://raw.githubusercontent.com/WB3IHY/DMRGateway-RD-NetLock/network-lock/install/netlock-setup.sh
NL=$H/netlock-setup.sh

step() { printf '\n==== %s\n' "$*"; }
die()  { printf '\nERROR: %s\nNothing more was done. Ask for help on the TGIF support group.\n' "$*"; back_ro; exit 1; }
pi()   { sudo -u pi-star -H "$@"; }       # git as pi-star: Scripts stays pi-star's

[ "$(id -u)" = 0 ] || { echo "Type it with sudo:  sudo sh tgif-install.sh"; exit 1; }
case "$MODEL" in
    NX4832K035|NX8048P070|NX8048K070|NX3224K024) ;;
    *) echo "Unknown screen $MODEL. Use NX4832K035 (3.5\"), NX8048P070 or NX8048K070 (7\"), NX3224K024 (2.4\")."; exit 1 ;;
esac
if [ -f /etc/pistar-os-release ]; then PS=5
elif [ -f /etc/pistar-release ]; then PS=4
else echo "This is not a Pi-Star hotspot."; exit 1
fi
# The 2.4": its original package (bash scripts in /usr/local/etc/Nextion_Support,
# flashed by NextionDriver): Pi-Star 3/4 only. Its TFT is left in Nextion_Temp.
if [ "$MODEL" = NX3224K024 ]; then
    [ "$PS" = 4 ] || { echo "The 2.4\" screen (NX3224K024) is for Pi-Star 3/4 only."; exit 1; }
    TFT=$H/Nextion_Temp/$MODEL.tft
else
    TFT=$T/$MODEL.tft
fi

# Pi-Star 3/4 runs read-only: writable now, read-only again at the end if it was
was_ro=""
back_ro() { [ -n "$was_ro" ] && { sync; mount -o remount,ro / 2>/dev/null; }; }
if [ "$PS" = 4 ] && grep -q ' / [a-z0-9]* ro[ ,]' /proc/mounts; then
    mount -o remount,rw / || { echo "ERROR: the card cannot be made writable."; exit 1; }
    was_ro=1
fi

echo "TGIFSpot screen install: Pi-Star $PS, screen $MODEL"

# ---------------------------------------------------------------- 1
step "1/6 Scripts"
if ! command -v git >/dev/null 2>&1; then
    if [ "$PS" = 5 ]; then
        echo "Installing git ..."
        apk add -q git >/dev/null 2>&1 || die "git could not be installed (apk add git)."
    else
        die "git is not installed."
    fi
fi
if [ -e "$S" ] && [ ! -d "$S/.git" ]; then
    old="$S.old-$(date +%Y%m%d-%H%M)"
    mv "$S" "$old" || die "cannot move the old $S aside."
    echo "The old Scripts folder (not from GitHub) is kept as $old"
fi
if [ ! -d "$S" ]; then
    pi git clone -q "$REPO" "$S" || die "Scripts could not be downloaded. Check the internet connection."
fi
chown -R pi-star:pi-star "$S"
pi git -C "$S" remote set-url origin "$REPO" &&
    pi git -C "$S" fetch -q --tags --force origin ||
    die "Scripts could not be downloaded. Check the internet connection."
tag=$(pi git -C "$S" describe --tags --abbrev=0 origin/main 2>/dev/null) || die "no Scripts release found."
# Scripts changed by hand: put the changes aside (git stash) before the release replaces them
if [ -n "$(pi git -C "$S" status --porcelain --untracked-files=no 2>/dev/null)" ]; then
    when=$(date +%Y-%m-%d-%H%M)
    if pi git -C "$S" -c user.name=tgif-install -c user.email=tgif-install@localhost \
            stash push -q -m "tgif-install $when: changes made by hand"; then
        echo "Your own changes in Scripts were put aside, not lost. To see them:"
        echo "  cd $S; git stash list; git stash show -p"
    else
        keep="$S.saved-$when"
        pi git -C "$S" diff --name-only HEAD 2>/dev/null | while IFS= read -r f; do
            [ -f "$S/$f" ] || continue
            mkdir -p "$keep/$(dirname "$f")" && cp -p "$S/$f" "$keep/$f" || exit 1
        done || { rm -rf "$keep"; die "your own changes in Scripts could not be saved, so nothing was changed."; }
        echo "Your own changes in Scripts could not be put aside with git, so the files"
        echo "you changed were copied to $keep"
    fi
fi
pi git -C "$S" checkout -q -f --detach "refs/tags/$tag" || die "Scripts $tag could not be put in place."
chmod +x "$S"/*.sh 2>/dev/null
echo "Scripts: release $tag"

# ---------------------------------------------------------------- 2
# WB3IHY's setup program: gateway, screen support and screen loader
cd "$H" || die "cannot open $H."
new=$NL.new
if wget -q -O "$new" "$NLURL" && [ "$(tail -n 1 "$new")" = 'main "$@"' ] && sh -n "$new"; then
    mv "$new" "$NL" || die "could not save $NL"
else
    rm -f "$new"
    die "WB3IHY's setup program could not be downloaded. Check the internet connection."
fi
if [ "$PS" = 5 ]; then
    step "2/6 NetLock gateway (WB3IHY), optional"
    gwv=$(/usr/bin/DMRGateway -v 2>/dev/null | awk '/version/ { print $3; exit }')
    case "$gwv" in
        *-RD)
            echo "The NetLock gateway is already installed ($gwv): nothing to do." ;;
        *)
            echo "The NetLock gateway shows the DMR network on the screen's top line."
            echo "DMR must already go through DMRGateway (set on the dashboard)."
            printf 'Install the NetLock gateway now? (y/n) [n]: '
            read -r a || a=n
            case "$a" in
                y|Y|yes|YES|Yes)
                    NL_UI=text sh "$NL" install || {
                        echo "The gateway was not installed (see above). Carrying on with the screen."
                        echo "To install it later:  sudo sh $NL install"
                    } ;;
                *)
                    echo "Skipped. To install it later:  sudo sh $NL install" ;;
            esac ;;
    esac
else
    step "2/6 NetLock gateway: Pi-Star 5 only, nothing to do"
fi

# ---------------------------------------------------------------- 3
if [ "$PS" = 5 ]; then
    step "3/6 Screen support (WB3IHY)"
    NL_UI=text sh "$NL" screen || die "screen support was not installed (see above)."
else
    step "3/6 Screen support: NextionDriver (Pi-Star $PS), nothing to install"
fi

# ---------------------------------------------------------------- 4
step "4/6 Screen loader (WB3IHY) and a test of the screen"
loader=yes
NL_UI=text sh "$NL" screen-probe || {
    loader=""
    echo "The screen test did not work (see above). Carrying on: the screen can still"
    echo "be loaded with the Flash page's OK to Flash button."
}

# ---------------------------------------------------------------- 5
step "5/6 The newest screen package"
sh "$S/gitcopy.sh" "$MODEL" Upgrade FF || die "the screen package was not installed (see above)."
[ -f "$TFT" ] || die "the package has no $MODEL.tft"

# ---------------------------------------------------------------- 6
step "6/6 Load the new screen"
if [ -n "$loader" ] && [ -f "$H/nxflash/nxflash.sh" ]; then
    # nxflash.sh asks "Load it now? (y/n)" and restarts the hotspot when done
    NXF_MODEL=$MODEL sh "$H/nxflash/nxflash.sh" "$TFT"
    echo ""
    echo "If the screen was not loaded: on the screen's Flash page press"
    echo "GIT Copy EA7KDO Upgrade, wait for the green OK to Flash button, press it."
else
    echo "On the screen's Flash page press GIT Copy EA7KDO Upgrade, wait for the"
    echo "green OK to Flash button, and press it."
fi
back_ro
exit 0
