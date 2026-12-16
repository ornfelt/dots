# The ports of dwm and dwmblocks: dwmr and dwmblocksr ({code_root_dir}/dev/rs), dwmc and dwmblocksc
# ({code_root_dir}/dev/c). make's targets complete by zsh's own _make, dwmr's tools/logo.py from its
# argparse (_repos.zsh).
#
#   dwmblocksr -<Tab>

_dwm_ports() {
    _arguments '(- *)-v[print the version and exit]'
}

_dwmblocks_ports() {
    _arguments \
        '-d[the delimiter between the blocks (default the config'\''s)]:delimiter:' \
        '-p[print the status to stdout, not to the root window'\''s name]' \
        '(- *)-v[print the version and exit]'
}

custom_completion_register _dwm_ports dwmr dwmc
custom_completion_register _dwmblocks_ports dwmblocksr dwmblocksc
