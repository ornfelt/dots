# Jedi Knight Galaxies ({code_root_dir}/code/cpp/JediKnightGalaxies), the Jedi Academy MP mod with its
# own OpenJK-based engine: jkgalaxies.<arch> and jkgalaxiesded.<arch>, run from the JA install that
# .jkg (run_jkg.sh) uses. The command line is _idtech.zsh's, with the cvars of codemp/ and shared/
# and JKG's game types (codemp/game/bg_public.h; the LMS ones are compiled out). Their names are
# JKG's own: they complete anywhere, the source found by its markers or as the clone.
#
#   jkgalaxies.x86_64 +set <Tab>                 the cvars
#   jkgalaxies.x86_64 +set g_gametype <Tab>      Free For All, Duel, ..., Warzone
#   jkgalaxiesded.x86_64 +set fs_game <Tab>      JKG

typeset -ga _jkg_game_types=(
    '0:Free For All' '1:Duel' '2:Power Duel' '3:Single Player' '4:Team FFA' '5:Capture the Flag' '6:Warzone'
)
_idtech_maps[jkg]=_ja_mp_maps
_idtech_renderers[jkg]=rd-galaxies
_idtech_game_type_lists[jkg]=_jkg_game_types
_idtech_mods[jkg]=JKG

_jkgalaxies() {
    local REPLY
    custom_completion_root code/cpp/JediKnightGalaxies codemp/game/z_global_defines.h shared/sys/sys_main.cpp \
        || { _message 'the JediKnightGalaxies source (for the cvars) not found'; return 1 }
    _idtech_args jkg $REPLY codemp shared
}
custom_completion_register _jkgalaxies jkgalaxies.x86_64 jkgalaxiesded.x86_64 jkgalaxies.$CPUTYPE jkgalaxiesded.$CPUTYPE
