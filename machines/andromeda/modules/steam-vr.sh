#!/usr/bin/env bash
# Steam Frame VR streaming launcher (Linux).
# Steam must be launched with these flags or the Frame silently falls back
# to 2D-only streaming (-vrlinkforceenable broadcasts VR Link).
# SteamVR (beta channel) must also be running, so this starts it.
set -euo pipefail

if pgrep -x steam >/dev/null 2>&1; then
  echo "Steam is already running — the VR flags only apply at startup." >&2
  echo "Quit Steam fully (Steam menu → Exit), then run steam-vr again." >&2
  exit 1
fi

export QT_QPA_PLATFORM=xcb
steam -pipewire -vrlinkforceenable &

for _ in $(seq 1 30); do
  pgrep -x steam >/dev/null 2>&1 && break
  sleep 1
done
sleep 3
steam steam://rungameid/250820 || true

wait
