#!/bin/bash
# Remove FrameCast from the Steam Frame, over adb from a PC or directly when run on the Frame: stop a running cast,
# stop and remove the dashboard panel service, and delete ~/FrameCast. Your settings file (framecast.conf) is kept, so a later ./install.sh uses it again.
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

if [ -d /opt/steamvr/bin/linuxarm64 ] && [ "$(uname -m)" = aarch64 ]; then
    frame_sh() { bash -c "$1"; }
    # A clone in ~/FrameCast itself is the install: deleting it would delete this script and your clone.
    if [ "$(cd "$(dirname "$0")" && pwd -P)" = "$(realpath -m "$DEST")" ]; then
        echo "this clone is $DEST itself; clone FrameCast to another folder to use this script, or delete $DEST yourself" >&2
        exit 1
    fi
else
    frame_sh() { adb shell "$1"; }
    adb get-state >/dev/null 2>&1 || { echo "no Steam Frame found over adb (or run this script on the Frame)" >&2; exit 1; }
fi

# The stop command sends STOP to the TV, and framecap turns SteamVR's own headset view leveling back on as it exits.
frame_sh "[ -x $DEST/framecast.sh ] && $DEST/framecast.sh stop >/dev/null 2>&1; \
    systemctl --user stop framecast.service >/dev/null 2>&1; \
    systemctl --user disable --now framecast-ui.service >/dev/null 2>&1; \
    rm -f $UNIT && systemctl --user daemon-reload && systemctl --user reset-failed >/dev/null 2>&1; \
    rm -f \"\${XDG_RUNTIME_DIR:-/run/user/1000}\"/framecast.*; true"

if [ "$purge" = 1 ]; then
    frame_sh "rm -rf $DEST"
    echo "removed $DEST and the framecast-ui service"
else
    frame_sh "[ -d $DEST ] && find $DEST -mindepth 1 -maxdepth 1 ! -name framecast.conf -exec rm -rf {} +; \
        rmdir $DEST 2>/dev/null; true"
    echo "removed FrameCast and the framecast-ui service; kept $DEST/framecast.conf (--purge removes it)"
fi
