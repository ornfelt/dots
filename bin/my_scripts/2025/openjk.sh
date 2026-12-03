#!/usr/bin/env bash
# openjk.sh - starts OpenJK (Jedi Academy multiplayer / single player, Jedi Outcast single player,
# the dedicated server) from the install its build tree puts in CMAKE_INSTALL_PREFIX.
#
# Usage examples (nothing runs without `run` as the first arg; the args after it in any order,
# case insensitive; `.openjk help` lists them all):
# cd into the repo and print how to run it, through this script and by hand (runs nothing):
# .openjk
#
# Jedi Academy multiplayer (the default), single player, Jedi Outcast:
# .openjk run
# .openjk run sp
# .openjk run jo
#
# the JA+ mod, on the rend2 renderer, windowed at 1600x900:
# .openjk run japp rend2 win size=1600x900
#
# a multiplayer map with bots, on a fresh config, writing qconsole.log:
# .openjk run map=mp/ffa3 bots fresh log
#
# a single player level with cheats (devmap), rebuilt (Debug) and installed first (a build that is
# newer than the install is installed on its own; noinstall skips that):
# .openjk run sp dev=t1_sour build config=Debug
#
# install / update the player model mods (~/Downloads/star_wars_ja_mods/players, or a mounted
# drive's 2024/star_wars_ja_mods/players) into the game's home first, and remove them again:
# .openjk run playermods dev win
# .openjk run playermods=remove
#
# a dedicated server, raw game args after the options (from the first + arg on):
# .openjk run ded map=mp/duel1 +set g_gametype 3
#
# print the bash line for this run instead of running it:
# .openjk run jo dev print

write_label() { printf '\033[90m%s\033[0m\n' "$1"; } # Dark gray
write_alt()   { printf '\033[35m%s\033[0m\n' "$1"; } # Magenta
write_extra() { printf '\033[34m%s\033[0m\n' "$1"; } # Blue
write_warn()  { printf '\033[33m%s\033[0m\n' "$1"; } # Dark yellow
write_ok()    { printf '\033[32m%s\033[0m\n' "$1"; } # Green
write_err()   { printf '\033[31m%s\033[0m\n' "$1"; } # Red

# When true, missing game data is extracted without asking first (the `yes` option does the same)
AUTO_COPY_DATA=false

if [[ -z "${code_root_dir:-}" ]]; then
    code_root_dir="$HOME"
    write_label "code_root_dir is not set - using $code_root_dir"
fi

# The checkout: the first of these that exists
REPO_ROOT_CANDIDATES=("$code_root_dir/Code/c++/OpenJK" "$code_root_dir/Code2/C++/OpenJK")
REPO_ROOT="${REPO_ROOT_CANDIDATES[0]}"
for repo_candidate in "${REPO_ROOT_CANDIDATES[@]}"; do
    if [[ -d "$repo_candidate" ]]; then REPO_ROOT="$repo_candidate"; break; fi
done
# Build trees: the build*/ dirs holding a CMake cache; the exes are in <tree>/ (Ninja / Makefiles,
# the config is the tree's CMAKE_BUILD_TYPE) or <tree>/<config>/ (Ninja Multi-Config). The tree /
# config with the newest exe of the game wins, and its CMAKE_INSTALL_PREFIX is where the game runs
# from
BUILD_DIR_PATTERN="build*"
CMAKE_CACHE_NAME="CMakeCache.txt"
INSTALL_PREFIX_VAR="CMAKE_INSTALL_PREFIX"
BUILD_TYPE_VAR="CMAKE_BUILD_TYPE"
CONFIG_TYPES_VAR="CMAKE_CONFIGURATION_TYPES"
PORTABLE_VAR="BuildPortableVersion"
CONFIGS=(Debug Release RelWithDebInfo MinSizeRel)
# Every run installs the tree first when it holds a built exe / library newer than the last install,
# or the last install came from another tree / config (the stamp in the install prefix records it)
INSTALL_STAMP_NAME="openjk_install_stamp.txt"
BUILD_TIME_FORMAT="%Y-%m-%d %H:%M:%S"

# A bare call cds into the repo and prints how to run it (show_usage), running nothing. The cd
# only reaches the calling shell when the script is sourced (the .zshrc alias sources it for a
# bare call), so a sourced script prints through a bash run of itself and returns here, before
# the bash-only code below
if (( $# == 0 )) && (return 0 2>/dev/null); then
    cd -- "$REPO_ROOT" || return 1
    bash "${BASH_SOURCE[0]:-$0}"
    return 0
fi

# The install prefix when no build tree names one; `build` configures build/ with it when no
# tree exists yet
DEFAULT_INSTALL_PREFIX="$HOME/.local/share/openjk"
DEFAULT_BUILD_DIR="build"
DEFAULT_CONFIG="RelWithDebInfo"
CONFIGURE_ARGS=("-D$INSTALL_PREFIX_VAR=$DEFAULT_INSTALL_PREFIX")
BUILD_JOBS="$(nproc 2>/dev/null || echo 4)"
ARCH="$(uname -m)"
BUILT_FILE_PATTERNS=("*.$ARCH" "*.so")

# The games: <install prefix>/<dir>/<exe>.<arch>, with the game data in <dir>/base/assets*.pk3
GAME_NAMES=(mp sp jo ded)
DEFAULT_GAME="mp"
declare -A GAME_ALIASES=([ja]=mp [multiplayer]=mp [jasp]=sp [singleplayer]=sp [jk2]=jo [josp]=jo [outcast]=jo [server]=ded [dedicated]=ded)
declare -A GAME_EXES=([mp]=openjk [sp]=openjk_sp [jo]=openjo_sp [ded]=openjkded)
declare -A GAME_DIRS=([mp]=JediAcademy [sp]=JediAcademy [jo]=JediOutcast [ded]=JediAcademy)
declare -A GAME_INFO=(
    [mp]="Jedi Academy multiplayer (also: ja, multiplayer)"
    [sp]="Jedi Academy single player (also: jasp, singleplayer)"
    [jo]="Jedi Outcast single player (also: jk2, josp, outcast)"
    [ded]="Jedi Academy dedicated server (also: server, dedicated)"
)
# dev / bots load this map; the server starts it with map (no cheats), the others with devmap
declare -A GAME_DEV_MAPS=([mp]=mp/ffa1 [sp]=yavin1 [jo]=kejim_post [ded]=mp/ffa1)
declare -A GAME_MAP_COMMANDS=([mp]=+devmap [sp]=+devmap [jo]=+devmap [ded]=+map)
MP_GAMES=(mp ded)
GAME_DATA_DIR_NAME="base"
GAME_DATA_PATTERN="assets*.pk3"

# Missing game data is extracted from <a mounted drive>/2024/<zip>; only base/assets*.pk3 is taken
HDD_DATA_DIR="2024"
# The Linux stand-ins for the drive roots of the ps1 (/media/2024, /media2/2024, /mnt/new, ...)
HDD_ROOT_GLOBS=(/media /media2 /mnt/* /media/* "/run/media/${USER:-}"/*)
declare -A GAME_DATA_ZIPS=([JediAcademy]=JK_JA_GameData.zip [JediOutcast]=jedi_outcast_gamedata.zip)
GAME_DATA_ZIP_ENTRY="$GAME_DATA_DIR_NAME/$GAME_DATA_PATTERN"

# playermods: the fork's installer copies the player model mods into the game's home base/ (Jedi
# Academy only) and writes a manifest there; the players dir is playermods=<dir>, else the first of
# <a mounted drive>/2024/<subpath> and ~/Downloads/<subpath> that exists
PLAYER_MODS_INSTALLER="tools/player_mods/install_player_mods.sh"
PLAYER_MODS_MANIFEST="player_mods_manifest.txt"
PLAYER_MODS_SUBPATH="star_wars_ja_mods/players"
PLAYER_MODS_TOKENS=(playermods pmods mods)
PLAYER_MODS_GAMES=(mp sp ded)

# Launch options (show_help)
ALIAS_NAME=".openjk"
RUN_COMMAND="run"
HELP_TOKENS=(help h)
PRINT_TOKENS=(print onlyprint showcmd)
OPTION_VALUE_SEPARATOR="="
PASSTHROUGH_PREFIX="+"
# cl_renderer is archived in the config, so vanilla is needed to leave rend2 again (mp only)
RENDERER_NAMES=(rend2 vanilla)
declare -A RENDERERS=([rend2]=rd-rend2 [vanilla]=rd-vanilla)
JAPLUS_MOD="japlus"
JAPLUS_TOKENS=(japp japlus)
BOTS=(Tavion Desann Alora)
BOT_SKILL="3"
BOT_WAIT_FRAMES="200"
WINDOWED_ARGS=(+set r_fullscreen 0)
FULLSCREEN_ARGS=(+set r_fullscreen 1)
LOG_ARGS=(+set logfile 2)
NO_BOTS_ARGS=(+set bot_enable 0)
NO_SOUND_ARGS=(+set s_initsound 0)
NO_SCALE_ARGS=(+set g_modelScale 0)
FRESH_HOME_DIR="${TMPDIR:-/tmp}/openjk-fresh"
# The game's own home (fs_homepath): configs, mods like japlus, qconsole.log. A portable build
# (BuildPortableVersion) has none: it uses the game's dir
DEFAULT_HOME_DIR="$HOME/.local/share/openjk"
# Exit code of a process the loader could not start (e.g. a missing shared library)
EXIT_LOADER_FAILED=127

join_by() {
    # join_by <separator> <items...>
    local separator="$1" first=true item
    shift
    for item in "$@"; do
        if $first; then first=false; else printf '%s' "$separator"; fi
        printf '%s' "$item"
    done
}

in_list() {
    # in_list <needle> <items...> - true when needle is one of the items
    local needle="$1" item
    shift
    for item in "$@"; do [[ "$item" == "$needle" ]] && return 0; done
    return 1
}

show_help() {
    local name
    write_alt "openjk - start OpenJK from the install of its newest build tree under $REPO_ROOT/$BUILD_DIR_PATTERN"
    cat <<EOF

Usage: $ALIAS_NAME $RUN_COMMAND [options] [+game args...]
Nothing runs without $RUN_COMMAND as the first arg; a bare $ALIAS_NAME cds into the repo and prints how to run it.
Options are case insensitive, in any order, with or without leading dashes.

Game (default $DEFAULT_GAME):
EOF
    for name in "${GAME_NAMES[@]}"; do
        printf '  %-6s %-28s %s\n' "$name" "${GAME_DIRS[$name]}/${GAME_EXES[$name]}.$ARCH" "${GAME_INFO[$name]}"
    done
    cat <<EOF

Build / install (the tree: the build*/ dir and config with the newest exe of the game; runs from its $INSTALL_PREFIX_VAR):
  tree=<dir>             this build dir instead (relative to the repo, or absolute)
  config=<name>          this config instead ($(join_by ' / ' "${CONFIGS[@]}"); $DEFAULT_CONFIG when nothing is built;
                         a single-config tree of another $BUILD_TYPE_VAR is reconfigured by build)
  build                  cmake --build, then cmake --install ($DEFAULT_BUILD_DIR/ configured when no tree exists)
  install                cmake --install, even when the install is up to date
  noinstall              don't install a build that is newer than the install (done on its own otherwise)

Game data:
  yes                    extract missing game data without asking (from <drive>/$HDD_DATA_DIR/${GAME_DATA_ZIPS[JediAcademy]} / ${GAME_DATA_ZIPS[JediOutcast]},
                         a drive under $(join_by ', ' /media /media2 /mnt/'<name>' /media/'<name>'))

Player mods (Jedi Academy: $(join_by ', ' "${PLAYER_MODS_GAMES[@]}"); the fork's $PLAYER_MODS_INSTALLER):
  $(join_by ' | ' "${PLAYER_MODS_TOKENS[@]}")  install / update the player model mods into <home>/$GAME_DATA_DIR_NAME first (unchanged
                         files are kept) - the fork's mod list, override pk3 and modelscale.cfg
  playermods=remove      remove what the installer put into <home>/$GAME_DATA_DIR_NAME first (its manifest)
  playermods=<dir>       install from this players dir (default <drive>/$HDD_DATA_DIR/$PLAYER_MODS_SUBPATH, else ~/Downloads/$PLAYER_MODS_SUBPATH)
  noscale                g_modelScale 0: the mods keep their own size (no modelscale.cfg / /modelscale)

Renderer / mods:
  $(join_by ' | ' "${RENDERER_NAMES[@]}")         cl_renderer rd-rend2 / rd-vanilla (mp only; it is remembered in the config)
  mod=<name>             fs_game <name> (a mod dir in the game's dir or in $DEFAULT_HOME_DIR)
  $(join_by ' | ' "${JAPLUS_TOKENS[@]}")         mod=$JAPLUS_MOD (JA+)

Window / sound:
  win                    windowed (r_fullscreen 0)
  full                   fullscreen (r_fullscreen 1)
  size=<W>x<H>           r_mode -1, r_customwidth / r_customheight
  nosound                s_initsound 0

Starting:
  dev                    ${GAME_MAP_COMMANDS[mp]} of the game's dev map (mp ${GAME_DEV_MAPS[mp]}, sp ${GAME_DEV_MAPS[sp]}, jo ${GAME_DEV_MAPS[jo]}; ded uses ${GAME_MAP_COMMANDS[ded]})
  dev=<map>, map=<map>   that map instead
  bots                   +addbot $(join_by ', ' "${BOTS[@]}") (skill $BOT_SKILL) on the map (the dev map if none; mp / ded)
  nobots                 bot_enable 0 (mp / ded)
  connect=<address>      +connect <address> instead of a map (mp)
  fresh                  empty fs_homepath at $FRESH_HOME_DIR (cleared each run)
  log                    logfile 2 (qconsole.log in <home>/<mod or base>)

Other:
  +...                   this arg and all after it go to the game as they are
  $(join_by ' | ' "${PRINT_TOKENS[@]}")  print the bash line for this run instead of running it
  $(join_by ' | ' "${HELP_TOKENS[@]}") (also -help, --help)  this help

The game data must be in <install>/<dir>/$GAME_DATA_DIR_NAME/$GAME_DATA_PATTERN (from the game's GameData/base).
The game's home is $DEFAULT_HOME_DIR, or the game's dir for a portable build ($PORTABLE_VAR).

Examples:
  $ALIAS_NAME $RUN_COMMAND japp rend2 win
  $ALIAS_NAME $RUN_COMMAND map=mp/ffa3 bots fresh log
  $ALIAS_NAME $RUN_COMMAND sp dev=t1_sour build config=Debug
  $ALIAS_NAME $RUN_COMMAND playermods dev win
  $ALIAS_NAME $RUN_COMMAND ded map=mp/duel1 +set g_gametype 3

EOF
    show_manual_run
}

show_usage() {
    # A bare call: how to run OpenJK, through this script and by hand
    write_alt "openjk - $REPO_ROOT"
    write_label "Run it through this script (the options after $RUN_COMMAND; '$ALIAS_NAME help' lists them):"
    write_extra "$ALIAS_NAME $RUN_COMMAND [$(join_by ' | ' "${GAME_NAMES[@]}")]"
    show_manual_run
}

show_manual_run() {
    # Prints how to build / install it and start each installed game by hand, without this script
    local name tree_rel prefix game_dir found=false
    local -a trees
    mapfile -t trees < <(find_build_trees)
    prefix="$(install_prefix_of "${trees[0]:-}")"
    tree_rel="${trees[0]:-$REPO_ROOT/$DEFAULT_BUILD_DIR}"
    tree_rel="${tree_rel#"$REPO_ROOT/"}"

    write_label "Or by hand - build and install (from $REPO_ROOT; into $prefix):"
    write_extra "cmake --build $tree_rel --parallel \$(nproc) && cmake --install $tree_rel"
    for name in "${GAME_NAMES[@]}"; do
        game_dir="$prefix/${GAME_DIRS[$name]}"
        [[ -x "$game_dir/${GAME_EXES[$name]}.$ARCH" ]] || continue
        if ! $found; then write_label "and run an installed game from its dir:"; found=true; fi
        write_extra "(cd $(format_shell_arg "$game_dir") && ./${GAME_EXES[$name]}.$ARCH)   # $name: ${GAME_INFO[$name]%% (*}"
    done
    if ! $found; then write_warn "Nothing is installed in $prefix yet."; fi
}

read_command() {
    # read_command <first arg> - returns on run; help shows the help, anything else the usage, and exits
    local name="${1#"${1%%[!-]*}"}"
    name="${name,,}"
    [[ "$name" == "$RUN_COMMAND" ]] && return
    if in_list "$name" "${HELP_TOKENS[@]}"; then
        show_help
        exit 0
    fi
    write_err "Nothing runs without $RUN_COMMAND as the first arg (got: $1)."
    show_usage
    exit 1
}

read_options() {
    # Sets the opt_* launch options from the script args; exits on an unknown one
    opt_help=false; opt_print_only=false; opt_game="$DEFAULT_GAME"; opt_tree=""; opt_config=""; opt_build=false
    opt_install=false; opt_no_install=false; opt_yes=false; opt_player_mods=""; opt_players_dir=""; opt_no_scale=false
    opt_renderer=""; opt_mod=""; opt_windowed=false; opt_fullscreen=false
    opt_size=""; opt_no_sound=false; opt_dev=false; opt_map=""; opt_bots=false; opt_no_bots=false; opt_connect=""
    opt_fresh=false; opt_log=false; opt_extra=()

    local raw name value config
    while (( $# > 0 )); do
        raw="$1"
        if [[ "$raw" == "$PASSTHROUGH_PREFIX"* ]]; then
            opt_extra=("$@")
            break
        fi

        name="${raw#"${raw%%[!-]*}"}"
        value=""
        if [[ "$name" == *"$OPTION_VALUE_SEPARATOR"* ]]; then
            value="${name#*"$OPTION_VALUE_SEPARATOR"}"
            name="${name%%"$OPTION_VALUE_SEPARATOR"*}"
        fi
        name="${name,,}"
        if [[ -n "$name" && -n "${GAME_ALIASES[$name]:-}" ]]; then name="${GAME_ALIASES[$name]}"; fi

        if in_list "$name" "${HELP_TOKENS[@]}"; then opt_help=true
        elif in_list "$name" "${PRINT_TOKENS[@]}"; then opt_print_only=true
        elif in_list "$name" "${GAME_NAMES[@]}"; then opt_game="$name"
        elif [[ "$name" == "tree" && -n "$value" ]]; then opt_tree="$value"
        elif [[ "$name" == "config" && -n "$value" ]] && config="$(canonical_config "$value")"; then opt_config="$config"
        elif [[ "$name" == "build" ]]; then opt_build=true
        elif [[ "$name" == "install" ]]; then opt_install=true
        elif [[ "$name" == "noinstall" ]]; then opt_no_install=true
        elif [[ "$name" == "yes" ]]; then opt_yes=true
        elif in_list "$name" "${PLAYER_MODS_TOKENS[@]}"; then
            if [[ -z "$value" ]]; then opt_player_mods="install"
            elif [[ "${value,,}" == "remove" || "${value,,}" == "uninstall" ]]; then opt_player_mods="remove"
            else opt_player_mods="install"; opt_players_dir="$value"
            fi
        elif [[ "$name" == "noscale" ]]; then opt_no_scale=true
        elif [[ -n "$name" && -n "${RENDERERS[$name]:-}" ]]; then opt_renderer="${RENDERERS[$name]}"
        elif [[ "$name" == "mod" && -n "$value" ]]; then opt_mod="$value"
        elif in_list "$name" "${JAPLUS_TOKENS[@]}"; then opt_mod="$JAPLUS_MOD"
        elif [[ "$name" == "win" ]]; then opt_windowed=true
        elif [[ "$name" == "full" ]]; then opt_fullscreen=true
        elif [[ "$name" == "size" && "$value" =~ ^[0-9]+x[0-9]+$ ]]; then opt_size="$value"
        elif [[ "$name" == "nosound" ]]; then opt_no_sound=true
        elif [[ "$name" == "dev" ]]; then opt_map="${value:-}"; opt_dev=true
        elif [[ "$name" == "map" && -n "$value" ]]; then opt_map="$value"; opt_dev=true
        elif [[ "$name" == "bots" ]]; then opt_bots=true
        elif [[ "$name" == "nobots" ]]; then opt_no_bots=true
        elif [[ "$name" == "connect" && -n "$value" ]]; then opt_connect="$value"
        elif [[ "$name" == "fresh" ]]; then opt_fresh=true
        elif [[ "$name" == "log" ]]; then opt_log=true
        else
            write_err "Unknown arg: $raw (tree= / config=<$(join_by '|' "${CONFIGS[@]}")> / mod= / size=<W>x<H> / map= / connect= need a value) - see '$ALIAS_NAME help'."
            exit 1
        fi
        shift
    done

    # dev / map= / bots load a map; a dev / bots without one (and a server) get the game's dev map
    if $opt_dev || $opt_bots || [[ "$opt_game" == "ded" ]]; then
        [[ -n "$opt_map" ]] || opt_map="${GAME_DEV_MAPS[$opt_game]}"
    fi
    if $opt_windowed && $opt_fullscreen; then write_warn "win and full both given - using full."; opt_windowed=false; fi
    if ! in_list "$opt_game" "${MP_GAMES[@]}"; then
        local -a ignored=()
        [[ -n "$opt_renderer" ]] && ignored+=("$opt_renderer")
        $opt_bots && ignored+=(bots)
        $opt_no_bots && ignored+=(nobots)
        [[ -n "$opt_connect" ]] && ignored+=("connect=$opt_connect")
        if (( ${#ignored[@]} > 0 )); then write_warn "$(join_by ', ' "${ignored[@]}") is multiplayer only - ignoring it for $opt_game."; fi
        opt_renderer=""; opt_bots=false; opt_no_bots=false; opt_connect=""
    fi
    if [[ -n "$opt_player_mods" ]] && ! in_list "$opt_game" "${PLAYER_MODS_GAMES[@]}"; then
        write_warn "playermods is for Jedi Academy ($(join_by ', ' "${PLAYER_MODS_GAMES[@]}")) - ignoring it for $opt_game."
        opt_player_mods=""
    fi
}

canonical_config() {
    # canonical_config <name> - prints the config of that name (any case); false when there is none
    local config
    for config in "${CONFIGS[@]}"; do
        if [[ "${config,,}" == "${1,,}" ]]; then printf '%s' "$config"; return 0; fi
    done
    return 1
}

find_build_trees() {
    # The build*/ dirs holding a CMake cache, newest cache first
    local dir
    for dir in "$REPO_ROOT"/$BUILD_DIR_PATTERN; do
        [[ -f "$dir/$CMAKE_CACHE_NAME" ]] && printf '%s %s\n' "$(stat -c %Y -- "$dir/$CMAKE_CACHE_NAME")" "$dir"
    done | sort -rn | cut -d' ' -f2-
}

cache_value() {
    # cache_value <tree> <var> - the tree's cached <var>:<TYPE>=<value>, else nothing
    if [[ -n "$1" && -f "$1/$CMAKE_CACHE_NAME" ]]; then
        sed -n "s/^$2:[A-Z]*=//p" "$1/$CMAKE_CACHE_NAME" | head -1
    fi
}

install_prefix_of() {
    # install_prefix_of <tree> - its cached CMAKE_INSTALL_PREFIX, else the default
    local prefix
    prefix="$(cache_value "$1" "$INSTALL_PREFIX_VAR")"
    printf '%s' "${prefix:-$DEFAULT_INSTALL_PREFIX}"
}

find_game_builds() {
    # find_game_builds <game> <config or ''> <trees...> - the game's exe in each tree's <config>/
    # (multi-config) or the tree itself (its CMAKE_BUILD_TYPE), newest first, as
    # <mtime>|<tree>|<config>|<exe>; only the given config when one is given
    local exe_name="${GAME_EXES[$1]}.$ARCH" config="$2" tree cfg exe tree_type
    local -a configs
    shift 2
    for tree in "$@"; do
        if [[ -n "$config" ]]; then configs=("$config"); else configs=("${CONFIGS[@]}"); fi
        for cfg in "${configs[@]}"; do
            exe="$tree/$cfg/$exe_name"
            [[ -f "$exe" ]] && printf '%s|%s|%s|%s\n' "$(stat -c %Y -- "$exe")" "$tree" "$cfg" "$exe"
        done
        exe="$tree/$exe_name"
        [[ -f "$exe" ]] || continue
        tree_type="$(cache_value "$tree" "$BUILD_TYPE_VAR")"
        if [[ -z "$config" || "${tree_type,,}" == "${config,,}" ]]; then
            printf '%s|%s|%s|%s\n' "$(stat -c %Y -- "$exe")" "$tree" "$tree_type" "$exe"
        fi
    done | sort -t'|' -k1,1 -rn
}

resolve_game() {
    # Sets tree_dir (tree=, else the tree with the newest exe of the game, else the newest tree,
    # else build/), tree_config (config=, else the newest exe's, else the tree's CMAKE_BUILD_TYPE,
    # else the default), tree_exe (the game's exe in it), install_prefix, game_dir, exe_path,
    # portable and home_dir (fs_homepath: fresh, else the game's dir of a portable build, else the
    # default home)
    local exe_name="${GAME_EXES[$opt_game]}.$ARCH" newest
    local -a trees
    if [[ -n "$opt_tree" ]]; then
        if [[ "$opt_tree" == /* ]]; then trees=("$opt_tree"); else trees=("$REPO_ROOT/$opt_tree"); fi
    else
        mapfile -t trees < <(find_build_trees)
    fi
    newest="$(find_game_builds "$opt_game" "$opt_config" "${trees[@]}" | head -1)"
    if [[ -n "$newest" ]]; then
        IFS='|' read -r _ tree_dir tree_config _ <<< "$newest"
    else
        tree_dir="${trees[0]:-$REPO_ROOT/$DEFAULT_BUILD_DIR}"
        tree_config=""
    fi
    if [[ -n "$opt_config" ]]; then tree_config="$opt_config"
    elif [[ -z "$tree_config" ]]; then tree_config="$(cache_value "$tree_dir" "$BUILD_TYPE_VAR")"
    fi
    tree_config="${tree_config:-$DEFAULT_CONFIG}"
    if [[ -d "$tree_dir/$tree_config" ]]; then tree_exe="$tree_dir/$tree_config/$exe_name"; else tree_exe="$tree_dir/$exe_name"; fi
    install_prefix="$(install_prefix_of "$tree_dir")"
    game_dir="$install_prefix/${GAME_DIRS[$opt_game]}"
    exe_path="$game_dir/$exe_name"
    portable=false
    [[ "$(cache_value "$tree_dir" "$PORTABLE_VAR")" =~ ^(ON|1|TRUE|YES)$ ]] && portable=true
    if $opt_fresh; then home_dir="$FRESH_HOME_DIR"; elif $portable; then home_dir="$game_dir"; else home_dir="$DEFAULT_HOME_DIR"; fi
}

needs_reconfigure() {
    # True when build has to reconfigure a single-config tree to another CMAKE_BUILD_TYPE (config=)
    local tree_type
    [[ -n "$opt_config" && -f "$tree_dir/$CMAKE_CACHE_NAME" ]] || return 1
    [[ -z "$(cache_value "$tree_dir" "$CONFIG_TYPES_VAR")" ]] || return 1
    tree_type="$(cache_value "$tree_dir" "$BUILD_TYPE_VAR")"
    [[ "${tree_type,,}" != "${opt_config,,}" ]]
}

get_build_commands() {
    # Sets build_commands: the bash lines configuring (when the tree has no cache, or has another
    # single config), building and installing the tree, as `build` / `install` ask
    build_commands=()
    if $opt_build; then
        if [[ ! -f "$tree_dir/$CMAKE_CACHE_NAME" ]]; then
            build_commands+=("cmake -S $(format_shell_arg "$REPO_ROOT") -B $(format_shell_arg "$tree_dir") $(format_args "-D$BUILD_TYPE_VAR=$tree_config" "${CONFIGURE_ARGS[@]}")")
        elif needs_reconfigure; then
            build_commands+=("cmake -S $(format_shell_arg "$REPO_ROOT") -B $(format_shell_arg "$tree_dir") -D$BUILD_TYPE_VAR=$tree_config")
        fi
        build_commands+=("cmake --build $(format_shell_arg "$tree_dir") --config $tree_config --parallel $BUILD_JOBS")
    fi
    if $opt_build || $opt_install; then
        build_commands+=("cmake --install $(format_shell_arg "$tree_dir") --config $tree_config")
    fi
}

build_and_install() {
    # Configures (when needed), builds and installs the tree, as `build` / `install` ask, and
    # stamps the install with the tree and config it came from
    if $opt_build; then
        if [[ ! -f "$tree_dir/$CMAKE_CACHE_NAME" ]]; then
            write_warn "No configured $tree_dir yet - configuring it."
            write_extra "cmake -S $REPO_ROOT -B $tree_dir -D$BUILD_TYPE_VAR=$tree_config ${CONFIGURE_ARGS[*]}"
            if ! cmake -S "$REPO_ROOT" -B "$tree_dir" "-D$BUILD_TYPE_VAR=$tree_config" "${CONFIGURE_ARGS[@]}"; then
                write_err "Configure failed."
                exit 1
            fi
        elif needs_reconfigure; then
            write_warn "$tree_dir is configured for $(cache_value "$tree_dir" "$BUILD_TYPE_VAR") - reconfiguring it for $tree_config."
            write_extra "cmake -S $REPO_ROOT -B $tree_dir -D$BUILD_TYPE_VAR=$tree_config"
            if ! cmake -S "$REPO_ROOT" -B "$tree_dir" "-D$BUILD_TYPE_VAR=$tree_config"; then
                write_err "Configure failed."
                exit 1
            fi
        fi
        write_extra "cmake --build $tree_dir --config $tree_config --parallel $BUILD_JOBS"
        if ! cmake --build "$tree_dir" --config "$tree_config" --parallel "$BUILD_JOBS"; then
            write_err "Build failed."
            exit 1
        fi
    fi
    write_extra "cmake --install $tree_dir --config $tree_config"
    if ! cmake --install "$tree_dir" --config "$tree_config"; then
        write_err "Install failed."
        exit 1
    fi
    install_prefix="$(install_prefix_of "$tree_dir")"
    printf '%s\n' "$(install_source)" > "$install_prefix/$INSTALL_STAMP_NAME"
    write_ok "Installed into $install_prefix."
}

install_source() {
    # What the install stamp records: the tree and config installed from
    printf '%s|%s' "$(realpath -m -- "$tree_dir")" "$tree_config"
}

get_install_reason() {
    # Sets install_reason: why the tree should be installed before this run, else empty - the game
    # is not installed, the last install came from another tree / config (or predates the stamp),
    # or a built exe / library is newer than it. Empty too when the tree holds no build of the game
    local stamp="$install_prefix/$INSTALL_STAMP_NAME" source pattern
    local -a newer name_args=()
    install_reason=""
    [[ -f "$tree_exe" ]] || return 0
    if [[ ! -x "$exe_path" ]]; then install_reason="$(basename -- "$exe_path") is not installed yet"; return 0; fi
    if [[ ! -f "$stamp" ]]; then install_reason="no install stamp in $install_prefix yet"; return 0; fi
    source="$(head -n 1 -- "$stamp")"
    if [[ "$source" != "$(install_source)" ]]; then install_reason="the install came from $source"; return 0; fi
    # the libraries are built in the tree's subdirs (only the exes go to its top / <config>/)
    for pattern in "${BUILT_FILE_PATTERNS[@]}"; do name_args+=(-o -name "$pattern"); done
    mapfile -t newer < <(find "$tree_dir" -name CMakeFiles -prune -o -type f \( "${name_args[@]:1}" \) -newer "$stamp" -printf '%T@ %f\n' 2>/dev/null | sort -rn | cut -d' ' -f2-)
    if (( ${#newer[@]} > 0 )); then
        install_reason="${#newer[@]} built file(s) newer than the install ($(join_by ', ' "${newer[@]:0:3}")$( (( ${#newer[@]} > 3 )) && printf ', ...'))"
    fi
}

find_hdd_file() {
    # find_hdd_file <subpath> - prints the first <mounted drive>/2024/<subpath> that exists
    local root candidate
    for root in "${HDD_ROOT_GLOBS[@]}"; do
        candidate="$root/$HDD_DATA_DIR/$1"
        if [[ -e "$candidate" ]]; then printf '%s' "$candidate"; return 0; fi
    done
    return 1
}

confirm_copy() {
    # confirm_copy <question> - true on y / yes (or AUTO_COPY_DATA / yes); no when stdin is not a terminal
    local answer
    if $AUTO_COPY_DATA || $opt_yes; then
        write_label "AUTO_COPY_DATA / yes is set - going ahead without asking."
        return 0
    fi
    if [[ ! -t 0 ]]; then
        write_warn "$1 - no (not a terminal; add 'yes')."
        return 1
    fi
    read -r -p "$1 [y/N] " answer
    answer="${answer,,}"
    [[ "$answer" == "y" || "$answer" == "yes" ]]
}

expand_game_data() {
    # expand_game_data <zip> - extracts the zip's base/assets*.pk3 into the game's base/ (nothing else)
    local data_dir="$game_dir/$GAME_DATA_DIR_NAME" entry name
    if ! command -v unzip >/dev/null 2>&1; then
        write_err "unzip is not installed - extract $GAME_DATA_ZIP_ENTRY from $1 into $data_dir by hand."
        return 1
    fi
    mkdir -p -- "$data_dir"
    while IFS= read -r entry; do
        name="${entry##*/}"
        if [[ -f "$data_dir/$name" ]]; then write_ok "$name already exists in $data_dir, skipping."; continue; fi
        write_label "Extracting $entry..."
        if unzip -j -o -q "$1" "$entry" -d "$data_dir"; then write_ok "Extracted $name -> $data_dir"; fi
    done < <(unzip -Z1 "$1" | tr '\\' '/' | grep -i -x "$GAME_DATA_DIR_NAME/${GAME_DATA_PATTERN//\*/[^/]*}")
}

sync_game_data() {
    # Extracts missing base/assets*.pk3 from <mounted drive>/2024/<the game's zip> (after one
    # confirmation); exits when the game's base/ still holds none
    local data_dir="$game_dir/$GAME_DATA_DIR_NAME" zip_name zip_path
    local -a paks
    mapfile -t paks < <(find "$data_dir" -maxdepth 1 -type f -iname "$GAME_DATA_PATTERN" -printf '%f\n' 2>/dev/null | sort)
    if (( ${#paks[@]} == 0 )); then
        zip_name="${GAME_DATA_ZIPS[${GAME_DIRS[$opt_game]}]}"
        if zip_path="$(find_hdd_file "$zip_name")"; then
            write_warn "No $GAME_DATA_PATTERN in $data_dir."
            if confirm_copy "Extract $GAME_DATA_ZIP_ENTRY from $zip_path?"; then expand_game_data "$zip_path"
            else write_warn "Skipped extracting."
            fi
        else
            write_warn "No mounted drive holds $HDD_DATA_DIR/$zip_name."
        fi
        mapfile -t paks < <(find "$data_dir" -maxdepth 1 -type f -iname "$GAME_DATA_PATTERN" -printf '%f\n' 2>/dev/null | sort)
    fi
    if (( ${#paks[@]} == 0 )); then
        write_err "No $GAME_DATA_PATTERN in $data_dir - copy them from the game's GameData/$GAME_DATA_DIR_NAME (or mount the drive with $HDD_DATA_DIR/)."
        exit 1
    fi
    write_label "Game data: $data_dir ($(join_by ', ' "${paks[@]}"))"
}

get_player_mods_command() {
    # Sets player_mods_cmd: the installer line installing (or removing) the player mods in the
    # game's home base/; false (with a warning) when the installer or the players dir is missing
    local installer="$REPO_ROOT/$PLAYER_MODS_INSTALLER" dest="$home_dir/$GAME_DATA_DIR_NAME" players
    player_mods_cmd=()
    if [[ ! -f "$installer" ]]; then
        write_warn "No $PLAYER_MODS_INSTALLER in $REPO_ROOT - not touching the player mods."
        return 1
    fi
    if [[ "$opt_player_mods" == "remove" ]]; then
        player_mods_cmd=(bash "$installer" --dest "$dest" --uninstall)
        return 0
    fi
    players="$opt_players_dir"
    [[ -n "$players" ]] || players="$(find_hdd_file "$PLAYER_MODS_SUBPATH")"
    [[ -n "$players" || ! -d "$HOME/Downloads/$PLAYER_MODS_SUBPATH" ]] || players="$HOME/Downloads/$PLAYER_MODS_SUBPATH"
    if [[ -z "$players" || ! -d "$players" ]]; then
        write_warn "No ${players:-<drive>/$HDD_DATA_DIR/$PLAYER_MODS_SUBPATH or ~/Downloads/$PLAYER_MODS_SUBPATH} - not installing the player mods."
        return 1
    fi
    player_mods_cmd=(bash "$installer" --players "$players" --dest "$dest" --game "$game_dir")
}

sync_player_mods() {
    # playermods: installs / updates (or removes) the player mods in <home>/base through the
    # fork's installer; reports what is installed either way (Jedi Academy only)
    local dest="$home_dir/$GAME_DATA_DIR_NAME" count
    in_list "$opt_game" "${PLAYER_MODS_GAMES[@]}" || return 0
    if [[ "$opt_player_mods" == "remove" && ! -f "$dest/$PLAYER_MODS_MANIFEST" ]]; then
        write_label "No player mods in $dest."
    elif [[ -n "$opt_player_mods" ]] && get_player_mods_command; then
        [[ "$opt_player_mods" == "install" ]] && mkdir -p -- "$dest"
        write_extra "$(format_args "${player_mods_cmd[@]}")"
        "${player_mods_cmd[@]}" || write_err "The player mods $opt_player_mods failed (see above)."
    fi
    if [[ -f "$dest/$PLAYER_MODS_MANIFEST" ]]; then
        count="$(grep -c -v '^#' "$dest/$PLAYER_MODS_MANIFEST" 2>/dev/null || true)"
        write_label "Player mods: $count files in $dest ($PLAYER_MODS_MANIFEST)$($opt_no_scale && printf ' - g_modelScale 0')"
    elif [[ "$opt_player_mods" == "install" ]]; then
        write_warn "Player mods: none in $dest."
    fi
}

get_launch_args() {
    # Sets launch_args: the cvars of the options, then the commands, then the raw args
    local bot
    launch_args=()
    if $opt_fresh; then launch_args+=(+set fs_homepath "$FRESH_HOME_DIR"); fi
    if [[ -n "$opt_mod" ]]; then launch_args+=(+set fs_game "$opt_mod"); fi
    if [[ -n "$opt_renderer" ]]; then launch_args+=(+set cl_renderer "$opt_renderer"); fi
    if $opt_windowed; then launch_args+=("${WINDOWED_ARGS[@]}"); fi
    if $opt_fullscreen; then launch_args+=("${FULLSCREEN_ARGS[@]}"); fi
    if [[ -n "$opt_size" ]]; then
        launch_args+=(+set r_mode -1 +set r_customwidth "${opt_size%x*}" +set r_customheight "${opt_size#*x}")
    fi
    if $opt_no_sound; then launch_args+=("${NO_SOUND_ARGS[@]}"); fi
    if $opt_log; then launch_args+=("${LOG_ARGS[@]}"); fi
    if $opt_no_bots; then launch_args+=("${NO_BOTS_ARGS[@]}"); fi
    if $opt_no_scale; then launch_args+=("${NO_SCALE_ARGS[@]}"); fi

    if [[ -n "$opt_connect" ]]; then
        if [[ -n "$opt_map" ]]; then write_warn "connect joins a server - ignoring the map."; fi
        launch_args+=(+connect "$opt_connect")
    elif [[ -n "$opt_map" ]]; then
        launch_args+=("${GAME_MAP_COMMANDS[$opt_game]}" "$opt_map")
        if $opt_bots; then
            launch_args+=(+wait "$BOT_WAIT_FRAMES")
            for bot in "${BOTS[@]}"; do launch_args+=(+addbot "$bot" "$BOT_SKILL"); done
        fi
    fi

    launch_args+=("${opt_extra[@]}")
}

reset_fresh_home() {
    # The `fresh` fs_homepath is emptied first, so no openjk.cfg carries over
    rm -rf -- "$FRESH_HOME_DIR"
    write_label "Fresh home: $FRESH_HOME_DIR"
}

format_shell_arg() {
    # Single-quotes an arg bash would split or expand
    if [[ "$1" =~ ^[A-Za-z0-9_./:=+,-]+$ ]]; then
        printf '%s' "$1"
    else
        printf "'%s'" "${1//\'/\'\\\'\'}"
    fi
}

format_args() {
    # The args as one bash-quoted string
    local arg first=true
    for arg in "$@"; do
        if $first; then first=false; else printf ' '; fi
        format_shell_arg "$arg"
    done
}

start_client() {
    # Runs the game from its install dir in the foreground (it loads its renderer and game
    # libraries and base/ from there)
    local exit_code=0
    (cd "$game_dir" && "./$(basename -- "$exe_path")" "$@") || exit_code=$?

    if (( exit_code == 0 )); then
        write_label "$(basename -- "$exe_path") exited (exit code 0)."
        return
    fi

    write_err "$(basename -- "$exe_path") exited with exit code $exit_code."
    if (( exit_code == EXIT_LOADER_FAILED )); then
        write_err "$EXIT_LOADER_FAILED: it could not be started - a shared library may be missing (ldd $exe_path)."
    fi
    write_err "Add 'log' for qconsole.log in $home_dir/${opt_mod:-$GAME_DATA_DIR_NAME} (crashlog-*.txt is written to $home_dir)."
    exit 1
}

script_args=("$@")
if (( $# == 0 )); then
    show_usage
    exit 0
fi
read_command "$1"
shift
read_options "$@"
if $opt_help; then
    show_help
    exit 0
fi

write_alt "openjk ($opt_game: ${GAME_INFO[$opt_game]%% (*})..."

if [[ ! -d "$REPO_ROOT" ]]; then
    write_err "OpenJK repo not found: $(join_by ' or ' "${REPO_ROOT_CANDIDATES[@]}")"
    exit 1
fi

resolve_game
get_launch_args

# A build newer than the install is installed first, unless noinstall (build / install do it anyway)
if ! $opt_build && ! $opt_install; then
    get_install_reason
    if [[ -n "$install_reason" ]] && $opt_no_install; then
        write_warn "Not installing the build in $tree_dir ($tree_config) - noinstall: $install_reason."
    elif [[ -n "$install_reason" ]]; then
        write_label "The build in $tree_dir ($tree_config) is installed first: $install_reason."
        opt_install=true
    fi
fi

if $opt_print_only; then
    # The bash lines reproducing this run (the game data check is left out)
    get_build_commands
    echo
    write_extra "# $ALIAS_NAME $(format_args "${script_args[@]}")"
    for line in "${build_commands[@]}"; do write_extra "$line"; done
    if $opt_fresh; then write_extra "rm -rf -- $(format_shell_arg "$FRESH_HOME_DIR")"; fi
    if [[ -n "$opt_player_mods" ]] && get_player_mods_command; then write_extra "$(format_args "${player_mods_cmd[@]}")"; fi
    write_extra "(cd $(format_shell_arg "$game_dir") && ./$(basename -- "$exe_path")${launch_args[*]:+ $(format_args "${launch_args[@]}")})"
    exit 0
fi

if $opt_build || $opt_install; then
    build_and_install
    resolve_game
fi

if [[ ! -x "$exe_path" ]]; then
    if [[ -f "$tree_exe" ]]; then
        write_err "$exe_path is not installed - drop 'noinstall' (or run cmake --install $tree_dir --config $tree_config)."
    else
        write_err "No $exe_path and no $tree_exe - add 'build' (builds and installs $tree_dir)."
    fi
    exit 1
fi

write_label "Using: $exe_path"
write_label "  installed $(date -r "$exe_path" +"$BUILD_TIME_FORMAT") from $tree_dir ($tree_config)"
sync_game_data
if $opt_fresh; then reset_fresh_home; fi
sync_player_mods
write_label "Home (fs_homepath): $home_dir$($portable && ! $opt_fresh && printf ' (portable build: the game dir)')"

echo

write_extra "(cd $game_dir && ./$(basename -- "$exe_path")${launch_args[*]:+ ${launch_args[*]}})"
start_client "${launch_args[@]}"
