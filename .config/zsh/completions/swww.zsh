# swww ({code_root_dir}/code/rs/swww), the Wayland wallpaper daemon: swww, the client, completed from
# its clap types (client/src, _rsargs.zsh: parsed, never run), and swww-daemon, whose hand-written
# loop (daemon/src/cli.rs) is mirrored here, as exes and with cargo run --bin swww-daemon in the
# checkout (cargo run --bin swww gets the client from the _repos fallback). The source is found by
# its markers (from the exe in target/) or as the clone.
#
#   swww img -<Tab>                  the transition options, ...
#   swww img -t <Tab>                the transitions of TransitionType's FromStr
#   swww-daemon --format <Tab>       argb, abgr, rgb, bgr

typeset -g _swww_markers='client/src/cli.rs daemon/src/cli.rs'

# reply = the names that TransitionType's FromStr takes (it is no ValueEnum)
_swww_transitions_read() {
    local line in_impl=0 match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line == *'FromStr for TransitionType'* ]] && in_impl=1
        (( in_impl )) || continue
        [[ $line =~ '^[[:space:]]*"([a-z]+)" => Ok' ]] && reply+=($match[1])
        [[ $line == '}' ]] && break
    done
}

_swww_transitions() {
    local REPLY
    custom_completion_root code/rs/swww ${=_swww_markers} || return 1
    local file=$REPLY/client/src/cli.rs
    local -a reply
    custom_completion_cached "swww transitions $file" $file -- _swww_transitions_read $file
    _wanted transitions expl 'transition (default simple)' compadd -a reply
}

_swww() {
    local REPLY
    custom_completion_root code/rs/swww ${=_swww_markers} || { _default; return }
    _rs_clap_bin $REPLY swww && _rs_clap -f $REPLY 'img/--transition-type=_swww_transitions' || _default
}
custom_completion_register _swww swww

_swww_daemon() {
    _arguments \
        '(-f --format)'{-f,--format}'[force a wl_shm format (default argb)]:format:((argb\:"the default, most widely supported" abgr rgb bgr xrgb\:"deprecated, argb"))' \
        '(-l --layer)'{-l,--layer}'[the layer of the background]:layer:((background\:"the default" bottom))' \
        '(-n --namespace)'{-n,--namespace}'[the wayland namespace appended to swww-daemon]:namespace:' \
        '--no-cache[do not load the last wallpaper of each output from the cache]' \
        '(-q --quiet)'{-q,--quiet}'[log errors only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(- *)'{-V,--version}'[print the version]'
}
custom_completion_register _swww_daemon swww-daemon

_swww_launch() {
    local REPLY
    custom_completion_root -m code/rs/swww ${=_swww_markers} || return 1
    _runner_cargo_workspace $REPLY swww swww=_swww swww-daemon=_swww_daemon
}
custom_completion_launcher _swww_launch cargo
