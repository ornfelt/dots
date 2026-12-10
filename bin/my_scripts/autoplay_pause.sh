#!/usr/bin/env bash
# Toggles the wow_autoplay pause (mod-backspace in awesome, dwm, dwmc, dwmr and
# i3). While logs/pause_autoplay exists in the wow_autoplay dir, every key, chat
# line and click the tool sends waits (held movement keys are let go); the run
# goes on by itself once the file is gone. The game and the run's timers keep
# going meanwhile, so keep the pause short.
#   autoplay_pause.sh           toggle, with a notification
#   autoplay_pause.sh --status  print paused / running

dir="${code_root_dir:-$HOME}/Code2/Wow/tools/my_wow/c#/wow_autoplay/logs"
file="$dir/pause_autoplay"

if [ "$1" = "--status" ]; then
    [ -e "$file" ] && echo paused || echo running
    exit 0
fi

mkdir -p "$dir"
if [ -e "$file" ]; then
    rm -f "$file"
    notify-send -t 1500 "wow_autoplay" "resumed"
else
    touch "$file"
    notify-send -t 1500 "wow_autoplay" "paused"
fi
