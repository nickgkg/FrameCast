#!/bin/bash
# Remove FrameCast from the Steam Frame over adb: stop a running cast, stop and remove the dashboard panel service,
# and delete ~/FrameCast. Your settings file (framecast.conf) is kept, so a later ./install.sh uses it again.
#
#   ./uninstall.sh          keep ~/FrameCast/framecast.conf
#   ./uninstall.sh --purge  delete it too
set -euo pipefail

DEST=/home/steamos/FrameCast
UNIT=/home/steamos/.config/systemd/user/framecast-ui.service

purge=0
case "${1:-}" in
    "") ;;
    --purge) purge=1 ;;
    *) echo "usage: $0 [--purge]" >&2; exit 2 ;;
esac

adb get-state >/dev/null 2>&1 || { echo "no Steam Frame found over adb" >&2; exit 1; }

# The stop command sends STOP to the TV, and framecap turns SteamVR's own headset view leveling back on as it exits.
adb shell "[ -x $DEST/framecast.sh ] && $DEST/framecast.sh stop >/dev/null 2>&1; \
    systemctl --user stop framecast.service >/dev/null 2>&1; \
    systemctl --user disable --now framecast-ui.service >/dev/null 2>&1; \
    rm -f $UNIT && systemctl --user daemon-reload && systemctl --user reset-failed >/dev/null 2>&1; \
    rm -f \"\${XDG_RUNTIME_DIR:-/run/user/1000}\"/framecast.*; true"

if [ "$purge" = 1 ]; then
    adb shell "rm -rf $DEST"
    echo "removed $DEST and the framecast-ui service"
else
    adb shell "[ -d $DEST ] && find $DEST -mindepth 1 -maxdepth 1 ! -name framecast.conf -exec rm -rf {} +; \
        rmdir $DEST 2>/dev/null; true"
    echo "removed FrameCast and the framecast-ui service; kept $DEST/framecast.conf (--purge removes it)"
fi
