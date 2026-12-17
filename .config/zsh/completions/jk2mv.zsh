# JK2MV ({code_root_dir}/code/cpp/jk2mv), the Jedi Outcast multiplayer engine: jk2mvmp and jk2mvded,
# run from build_new/out/Release by .jk2mv (run_jk2mv.sh). The command line is _idtech.zsh's, with
# the cvars of src/, JK2's game types (src/game/bg_public.h) and its MP maps (assets0-2.pk3), plus
# -maxfds of sys_unix.cpp. Their names are JK2MV's own: they complete anywhere, the source found by
# its markers or as the clone. Its build/*.sh scripts take no args.
#
#   jk2mvmp +set <Tab>                   the cvars (mv_*, cl_*, ...)
#   jk2mvded +map <Tab>                  ffa_bespin, duel_pit, ctf_yavin, ...
#   jk2mvmp +set g_gametype <Tab>        Free For All, Holocron, ..., Capture the Ysalimari

typeset -ga _jk2_mp_maps=(
    ffa_{bespin,deathstar,imperial,ns_hideout,ns_streets,raven,yavin}
    duel_{bay,bespin,carbon,hangar,jedi,pit,temple,training} ctf_{bespin,imperial,ns_streets,yavin}
)
typeset -ga _jk2_mp_game_types=(
    '0:Free For All' '1:Holocron' '2:Jedi Master' '3:Duel' '4:Single Player' '5:Team FFA' '6:Saga (unused)'
    '7:Capture the Flag' '8:Capture the Ysalimari'
)
_idtech_maps[jk2_mp]=_jk2_mp_maps
_idtech_renderers[jk2_mp]=''
_idtech_game_type_lists[jk2_mp]=_jk2_mp_game_types
_idtech_mods[jk2_mp]=base

_jk2mv() {
    local REPLY
    custom_completion_root code/cpp/jk2mv src/sys/sys_unix.cpp src/game/bg_public.h CVARS.rst \
        || { _message 'the jk2mv source (for the cvars) not found'; return 1 }
    _idtech_args jk2_mp $REPLY src -- \
        '-maxfds[the most files that the engine may open]:files:(1024 4096 8192)'
}
custom_completion_register _jk2mv jk2mvmp jk2mvded
