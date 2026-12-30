#!/bin/sh
############################################################
#  This script will automate the process of                #
#  Updating the Scripts Directory                          #
#  Like gitcopy.sh Upgrade: the NEWEST TAG of the Scripts  #
#  repo, never untagged work.  "update.sh Main" = newest   #
#  main (testing).  Then the ID database (getstripped.sh). #
#  git runs as pi-star, so Scripts/.git stays pi-star's.   #
#                                                          #
#  Also runs straight from GitHub, so it works when        #
#  Scripts is old, has no update.sh, or is missing (the    #
#  screen's Update Scripts button does this):              #
#    sudo sh -c 'wget -qO /tmp/tgif-update.sh https://raw.githubusercontent.com/TGIF-Network/Scripts/main/update.sh && sh /tmp/tgif-update.sh'
#  It prints ONE line (the screen shows it):               #
#    Scripts Directory Updated: <tag>   or   ERROR: ...    #
#                                                          #
#  VE3RD                                      2020/04/08   #
#  VE3RD  plain sh, Pi-Star 4 and 5, newest tag 2026-12-20 #
#  VE3RD  Pi-Star 5: git missing -> apk add git; runs from #
#         GitHub: no Scripts -> clone, not a clone ->      #
#         kept as Scripts.old-DATE, then clone 2026-12-30  #
############################################################
D=/home/pi-star/Scripts
REPO=https://github.com/TGIF-Network/Scripts

fail() { echo "ERROR: $*"; back_ro; exit 1; }

# git as pi-star, also when the screen runs this with sudo
g() {
    if [ "$(id -u)" = "0" ]; then
        sudo -u pi-star -H git "$@"
    else
        git "$@"
    fi
}

# Pi-Star 4 runs read-only: writable now, back to read-only at the end
ro=""
back_ro() { [ -n "$ro" ] && { sync; sudo mount -o remount,ro / 2>/dev/null; }; }
if command -v systemctl >/dev/null 2>&1 && grep -q ' / [a-z0-9]* ro[ ,]' /proc/mounts; then
    sudo mount -o remount,rw / 2>/dev/null || { echo "ERROR: the card cannot be made writable"; exit 1; }
    ro=1
fi

# Pi-Star 5: a Pi-Star update removes git; put it back (as gitcopy.sh does)
if ! command -v git >/dev/null 2>&1; then
    if [ -x /sbin/apk ] && { [ -d /etc/mmdvmhost ] || [ -x /usr/bin/pistar-mcp ]; }; then
        sudo /sbin/apk add -q git >/dev/null 2>&1
    fi
    command -v git >/dev/null 2>&1 || fail "git is not installed"
fi

# An old Scripts that is not a git clone: kept aside, then a fresh clone
if [ -e "$D" ] && [ ! -d "$D/.git" ]; then
    sudo mv "$D" "$D.old-$(date +%Y%m%d-%H%M)" || fail "cannot move the old Scripts aside"
fi
if [ ! -d "$D" ]; then
    g clone -q "$REPO" "$D" >/dev/null 2>&1 || fail "Scripts download failed. Internet?"
fi

# earlier versions ran git as root: give it back to pi-star
sudo chown -R pi-star:pi-star "$D"

# never throw away changes made here
if [ -n "$(g -C "$D" status --porcelain --untracked-files=no 2>/dev/null)" ]; then
    fail "Scripts has local changes, not updated"
fi

g -C "$D" remote set-url origin "$REPO" 2>/dev/null
g -C "$D" fetch -q --tags --force origin >/dev/null 2>&1 || fail "download failed"

if [ "$(echo "$1" | tr '[:lower:]' '[:upper:]')" = "MAIN" ]; then
    { g -C "$D" checkout -q main && g -C "$D" merge -q --ff-only origin/main; } >/dev/null 2>&1 || fail "update to main failed"
    tag="main-$(g -C "$D" describe --tags --always)"
else
    tag=$(g -C "$D" describe --tags --abbrev=0 origin/main 2>/dev/null)
    [ -n "$tag" ] || fail "no tagged release of Scripts"
    g -C "$D" checkout -q -f --detach "refs/tags/$tag" >/dev/null 2>&1 || fail "update to $tag failed"
fi
sudo chmod +x "$D"/*.sh 2>/dev/null

sudo "$D/getstripped.sh" >/dev/null 2>&1

back_ro
echo "Scripts Directory Updated: $tag"
