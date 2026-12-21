#!/bin/sh
set -e

export XDG_RUNTIME_DIR=/tmp/pulse
export PULSE_RUNTIME_PATH=/tmp/pulse
mkdir -p "$PULSE_RUNTIME_PATH"
chmod 700 "$PULSE_RUNTIME_PATH"

if command -v pulseaudio >/dev/null 2>&1; then
  pulseaudio --kill >/dev/null 2>&1 || true
  rm -f "$PULSE_RUNTIME_PATH/pid" "$PULSE_RUNTIME_PATH/native"
  pulseaudio -D -n \
    --exit-idle-time=-1 \
    --disallow-exit \
    --load="module-native-protocol-unix socket=$PULSE_RUNTIME_PATH/native auth-anonymous=1" \
    --load="module-null-sink sink_name=varian_sink sink_properties=device.description=VarianAudio" \
    --load="module-always-sink" \
    --log-level=error || true
  export PULSE_SERVER="unix:$PULSE_RUNTIME_PATH/native"
  export PULSE_SINK="varian_sink"
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if command -v pactl >/dev/null 2>&1 && pactl info >/dev/null 2>&1; then
      pactl set-default-sink varian_sink >/dev/null 2>&1 || true
      break
    fi
    sleep 0.2
  done
fi

# Clean stale Chrome singleton locks when container restarts with a new hostname.
PROFILE_PATH="${PROFILE_DIR:-/data/chrome-profile}"
if [ -d "$PROFILE_PATH" ]; then
  rm -f "$PROFILE_PATH/SingletonLock" "$PROFILE_PATH/SingletonSocket" "$PROFILE_PATH/SingletonCookie"
fi

exec "$@"
