#!/usr/bin/env bash
# Drop-down terminal (SUPER+`): slides down over the TV screen on any channel; press again to hide.
. "$(dirname "$(readlink -f "$0")")/lib.sh"
exec </dev/null >/dev/null 2>&1

addr=$(hyprctl clients -j 2>/dev/null | jq -r '[.[] | select(.class == "tvdrop")][0].address // empty')
if [ -n "$addr" ]; then
    hyprctl dispatch 'hl.dsp.workspace.toggle_special("dropdown")'
    exit 0
fi
exec "$DIR/tvfloat.sh" --top 45 --special dropdown tvdrop 0 0 "$DIR/tvkitty.sh" --mine --class tvdrop
