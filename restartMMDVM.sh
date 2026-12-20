#!/bin/sh
############################################################
#  This script will restart MMDVM                          #
#  Pi-Star 4: systemctl (and back to read-only)            #
#  Pi-Star 5: MMDVM-Host is run by pistar-mcp, not by the  #
#    OpenRC service: rc-service would start a SECOND one.  #
#    Nothing is done there until the pistar-mcp way is     #
#    known (asked WB3IHY).                                 #
#                                                          #
#  VE3RD                                      2025/01/18   #
#  VE3RD  plain sh, Pi-Star 4 and 5           2026-12-20   #
############################################################

if command -v systemctl >/dev/null 2>&1; then
    sudo mount -o remount,rw /
    sudo systemctl restart mmdvmhost.service
    sudo mount -o remount,ro /
else
    echo "Pi-Star 5: MMDVM-Host is managed by pistar-mcp, not restarted"
fi
