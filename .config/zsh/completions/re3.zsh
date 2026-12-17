# re3 / reVC ({code_root_dir}/code/cpp/re3 and re3_vice, the miami branch): the GTA III and Vice City
# exes. The skeleton's command line (src/skel/skeleton.cpp, rsPreInitCommandLine) knows two
# switches; any other word goes to rsFILELOAD. -console is only read on Windows. .re3 / .re3_vice
# (run_re3.sh, run_re3_vice.sh) take no args.
#
#   re3 -<Tab>          -vms, -animviewer

_re3() {
    _arguments \
        '-vms[ask for the video mode at startup]' \
        '-animviewer[the model / animation viewer (not in MASTER builds)]'
}
custom_completion_register _re3 re3 reVC
