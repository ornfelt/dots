# copy_runtime_data.py of the server ports in {code_root_dir}/dev/cs, dev/rs and dev/go (vmangos, MangosZero,
# CMaNGOS Classic and TBC, AzerothCore, TrinityCore): copies the confs and the extracted data from a
# C++ build. One completion for all of them, each script's options and sets read from its own source:
#
#   ./copy_runtime_data.py --<Tab>
#   python copy_runtime_data.py --sets conf,<Tab>      the sets, and the groups conf / data
#   python copy_runtime_data.py --profiles <Tab>       core, npcbots, playerbots (AzerothCore)

# the dirs under dbc/ that vmangos' extractors write, by their client build
_copy_runtime_data_client_builds() {
    local -a builds=(
        '5875:1.12.1 (the default)' '5464:1.11.2' '5302:1.10.2' '5086:1.9.4' '4878:1.8.4' '4695:1.7.1'
        '4544:1.6.1' '4449:1.5.1' '4375:1.4.2' '4297:1.3.1' '4222:1.2.4'
    )
    _describe -V -t builds 'client build' builds
}

_copy_runtime_data() {
    _py_argparse \
        '--sets=_py_comma_words set ALL_SETS SET_GROUPS' \
        '--skip=_py_comma_words set ALL_SETS SET_GROUPS' \
        '--profiles=_py_comma_words profile ALL_PROFILES' \
        '--client-build=_copy_runtime_data_client_builds'
}

custom_completion_script _copy_runtime_data copy_runtime_data.py
