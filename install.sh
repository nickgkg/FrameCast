#!/bin/bash
# Install FrameCast on the Steam Frame, build it there, and start the dashboard panel.
#
# Run it on a PC: it copies the files to the Frame over adb. Run it on the Frame itself (for example in Konsole in the
# Desktop app): it copies them locally, and adb is not needed.
set -euo pipefail
cd "$(dirname "$0")"

DEST=/home/steamos/FrameCast
GO_CHROMECAST_URL=https://github.com/vishen/go-chromecast/releases/download/v0.3.4/go-chromecast_Linux_arm64.tar.gz
FRAMECAST_SENDER_URL=https://github.com/nickgkg/FrameCast/releases/latest/download/framecast_sender-linux-arm64
VRLIB=/opt/steamvr/bin/linuxarm64
UNIT_DIR=/home/steamos/.config/systemd/user

# On the Frame: SteamVR for arm64 is installed here.
if [ -d "$VRLIB" ] && [ "$(uname -m)" = aarch64 ]; then ON_FRAME=1; else ON_FRAME=0; fi
# frame_sh CMD: run a shell command on the Frame. copy_to SRC... DIR_OR_FILE: copy files to the Frame.
frame_sh() { if [ "$ON_FRAME" = 1 ]; then bash -c "$1"; else adb shell "$1"; fi; }
copy_to() {
    if [ "$ON_FRAME" = 1 ]; then
        local dst="${!#}" f
        for f in "${@:1:$#-1}"; do
            # A clone in ~/FrameCast itself already has its files in place.
            local t="$dst"; [ -d "$dst" ] && t="$dst/$(basename "$f")"
            [ "$(realpath "$f")" = "$(realpath -m "$t")" ] || cp -f "$f" "$t"
        done
    else
        adb push "$@" >/dev/null
    fi
}
if [ "$ON_FRAME" = 0 ]; then
    adb get-state >/dev/null 2>&1 || { echo "no Steam Frame found over adb (or run this script on the Frame)" >&2; exit 1; }
fi

if [ ! -x bin/go-chromecast ]; then
    mkdir -p bin
    curl -sL "$GO_CHROMECAST_URL" | tar xz -C bin go-chromecast
fi

# Prebuilt sender from the latest GitHub release, unless you built your own (sender/build-sender.sh).
if [ ! -x bin/framecast_sender ]; then
    mkdir -p bin
    curl -fsSL -o bin/framecast_sender "$FRAMECAST_SENDER_URL" || {
        echo "Cannot download framecast_sender; build it with sender/build-sender.sh" >&2
        rm -f bin/framecast_sender
        exit 1
    }
    chmod +x bin/framecast_sender
fi

frame_sh "mkdir -p $DEST/bin $DEST/src $UNIT_DIR"
copy_to src/framecap.cpp src/stabilize.comp src/framecast-ui.cpp src/openvr.h src/castserver.py src/hwenc.c "$DEST/src"
# Copy to new names and rename: overwriting a running binary in place crashes it (SIGBUS).
copy_to bin/go-chromecast "$DEST/bin/go-chromecast.new"
copy_to bin/framecast_sender "$DEST/bin/framecast_sender.new"
frame_sh "cd $DEST/bin && mv -f go-chromecast.new go-chromecast && mv -f framecast_sender.new framecast_sender"
copy_to framecast.sh framecast.conf.example "$DEST"
copy_to framecast-ui.service "$UNIT_DIR"
frame_sh "cd $DEST && chmod +x framecast.sh bin/go-chromecast bin/framecast_sender && \
    glslc -O -mfmt=c src/stabilize.comp -o src/stabilize_spv.h && \
    gcc -O2 -Wall src/hwenc.c -o bin/hwenc.new && mv -f bin/hwenc.new bin/hwenc && \
    g++ -O2 -std=c++17 -Isrc src/framecap.cpp -o bin/framecap.new \
        -L$VRLIB -Wl,-rpath,$VRLIB -lopenvr_api -lvulkan && mv -f bin/framecap.new bin/framecap && \
    g++ -O2 -std=c++17 src/framecast-ui.cpp -o bin/framecast-ui \$(pkg-config --cflags --libs cairo) \
        -L$VRLIB -Wl,-rpath,$VRLIB -lopenvr_api -lvulkan -lpthread && \
    { [ -f framecast.conf ] || cp framecast.conf.example framecast.conf; } && \
    systemctl --user daemon-reload && \
    systemctl --user enable framecast-ui.service >/dev/null 2>&1 && \
    systemctl --user restart framecast-ui.service"
echo "installed to $DEST; the 'Cast to TV' panel is in the SteamVR dashboard"
