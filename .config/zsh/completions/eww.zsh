# eww ({code_root_dir}/code/rs/eww, ElKowar's wacky widgets): the eww exe, completed from its clap
# types (crates/eww/src, _rsargs.zsh: parsed, never run), so its subcommands and options follow the
# checkout. The source is found by its markers (from the exe in target/) or as the clone; cargo run
# -- in the checkout already gets the same from the _repos fallback.
#
#   eww <Tab>                    daemon, open, close, update, ...
#   eww open --<Tab>             --screen, --pos, --size, --anchor, ...

_eww() {
    local REPLY
    custom_completion_root code/rs/eww crates/eww/Cargo.toml crates/yuck/Cargo.toml || { _default; return }
    _rs_clap_bin $REPLY/crates/eww eww && _rs_clap -f $REPLY || _default
}
custom_completion_register _eww eww
