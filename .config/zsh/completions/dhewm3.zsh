# dhewm3 and dhewm3ded ({code_root_dir}/dev/cpp/dhewm3, the fork, id Tech 4): console commands after
# a +, each with the words up to the next +, as framework/Common.cpp's help describes them. The cvars
# are read from the idCVar declarations of neo/ (name, description, type, range, value lists; with
# python, never run), the maps from the maps/*.map in the data's .pk4 files: base/ and the fs_game
# mod of the line, under fs_basepath of the line, else the dir of the exe, the cwd, the build dir.
# run_dhewm3.sh (.dhewm3) takes no args.
#
#   dhewm3 +<Tab>                       the commands
#   dhewm3 +set <Tab>                   the cvars, with their description
#   dhewm3 +set r_mode <Tab>            the video modes; booleans 0 / 1, lists and small ranges
#   dhewm3 +set fs_game <Tab>           the mod dirs next to base/
#   dhewm3 +map <Tab>                   game/mars_city1, ..., game/mp/d3dm1, ...

typeset -g _dhewm3_markers='neo/framework/Common.cpp neo/idlib/Str.cpp'
typeset -g _dhewm3_sep=$'\x1f'
typeset -g _dhewm3_value_sep=$'\x1e'

# reply = <cvar>\x1f<default>\x1f<bool|int|float|map|>\x1f<description>\x1f<values, \x1e between>
_dhewm3_cvars_read() {
    reply=("${(@f)$(python3 -I - $1 <<'EOF'
import os, re, sys
root = sys.argv[1]
SEP, VSEP = '\x1f', '\x1e'
STR = r'"(?:[^"\\]|\\.)*"'
decl = re.compile(r'idCVar\s+[\w:]+\s*\(\s*"(\w+)"\s*,\s*(' + STR + r'|[^,]+?)\s*,\s*([^,]*?)\s*,\s*((?:'
                  + STR + r'\s*)+)([^;]*?)\)\s*;', re.S)
def strings(text):
    return [s.replace('\\n', ' ').replace('\\"', '"') for s in re.findall(r'"((?:[^"\\]|\\.)*)"', text)]
seen = {}
for dp, dn, fn in os.walk(os.path.join(root, 'neo')):
    dn[:] = [d for d in dn if d not in ('libs', 'tools')]
    for f in sorted(fn):
        if not f.endswith('.cpp'):
            continue
        try:
            src = open(os.path.join(dp, f), encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        for m in decl.finditer(src):
            name, default, flags, desc, rest = m.groups()
            if name in seen:
                continue
            kind = ('bool' if 'CVAR_BOOL' in flags else 'int' if 'CVAR_INTEGER' in flags
                    else 'float' if 'CVAR_FLOAT' in flags else '')
            values = []
            if kind == 'bool':
                values = ['0', '1']
            rng = re.match(r'\s*,\s*(-?[\d.]+)f?\s*,\s*(-?[\d.]+)f?', rest)
            if rng and kind == 'int' and 0 < float(rng.group(2)) - float(rng.group(1)) <= 20:
                values = [str(v) for v in range(int(float(rng.group(1))), int(float(rng.group(2))) + 1)]
            arr = re.match(r'\s*,\s*([A-Za-z_]\w*)\b', rest)
            if arr:
                lst = re.search(r'\b' + arr.group(1) + r'\s*\[\s*\]\s*=\s*\{([^}]*)\}', src)
                if lst:
                    values = strings(lst.group(1))
            if 'ArgCompletion_MapName' in rest:
                kind = 'map'
            if default.startswith('"'):
                default = strings(default)[0]
            else:
                idx = re.match(r'(\w+)\s*\[\s*(\d+)\s*\]', default)
                default = values[int(idx.group(2))] if idx and arr and int(idx.group(2)) < len(values) else ''
            seen[name] = [default, kind, ' '.join(''.join(strings(desc)).split()), values]
        if 'r_vidModes[]' in src and 'r_mode' in seen:
            seen['r_mode'][3] = ['-1:custom, r_customWidth x r_customHeight'] + [
                '%s:%s' % m for m in re.findall(r'"Mode\s+(\d+):\s*(\d+x\d+)"', src)]
for name, (default, kind, desc, values) in sorted(seen.items()):
    print(SEP.join((name, default, kind, desc, VSEP.join(values))))
EOF
)}")
}

# reply = the maps in the .pk4 files of the dirs given
_dhewm3_maps_read() {
    reply=("${(@f)$(python3 -I - $@ <<'EOF'
import glob, os, re, sys, zipfile
names = set()
for d in sys.argv[1:]:
    for pk4 in glob.glob(os.path.join(d, '*.pk4')):
        try:
            for n in zipfile.ZipFile(pk4).namelist():
                m = re.match(r'maps/(.+)\.map$', n, re.I)
                if m:
                    names.add(m.group(1))
        except (OSError, zipfile.BadZipFile):
            pass
print('\n'.join(sorted(names)))
EOF
)}")
}

# the value of +set <cvar> $1 on the line, else nothing
_dhewm3_line_cvar() {
    local -i at
    REPLY=
    for (( at = 2; at < CURRENT - 2; at++ )); do
        [[ ${words[at]:l} == +set* && ${words[at+1]} == $1 ]] && REPLY=${~words[at+2]}
    done
}

# REPLY = the dir that holds base/: fs_basepath of the line, the exe's dir, the cwd, the build dir
_dhewm3_basepath() {
    local exe=${words[1]/#\~/$HOME} dir
    _dhewm3_line_cvar fs_basepath
    [[ -n $REPLY && -d $REPLY ]] && return 0
    [[ $exe == */* ]] && exe=${exe:a:h} || exe=
    for dir in $exe $PWD $_dhewm3_root/build ${XDG_DATA_HOME:-$HOME/.local/share}/dhewm3; do
        [[ -d $dir/base ]] && { REPLY=$dir; return 0 }
    done
    REPLY=
    return 1
}

_dhewm3_maps() {
    local REPLY
    _dhewm3_basepath || { _message -e maps 'map (game/mars_city1): no base/ dir found'; return }
    local -a dirs=($REPLY/base)
    local base=$REPLY
    _dhewm3_line_cvar fs_game
    [[ -n $REPLY && -d $base/$REPLY ]] && dirs+=($base/$REPLY)
    custom_completion_cached "dhewm3 maps $dirs" $dirs ${^dirs}/*.pk4(N) -- _dhewm3_maps_read $dirs
    _wanted maps expl 'map' compadd -a reply
}

# the mods: the dirs next to base/
_dhewm3_mods() {
    local REPLY
    local -a mods=(d3xp)
    _dhewm3_basepath && mods+=($REPLY/*(N/:t))
    mods=(${(u)mods:#base})
    _wanted mods expl 'mod' compadd -a mods
}

_dhewm3_cvars_load() {
    custom_completion_cached "dhewm3 cvars $_dhewm3_root" $_dhewm3_root/neo/{framework,renderer,sound,sys,game,d3xp}(N) \
        $_dhewm3_root/neo/{framework,renderer,sound,sys}/*.cpp(N) $_dhewm3_root/neo/{game,d3xp}/gamesys/SysCvar.cpp(N) -- \
        _dhewm3_cvars_read $_dhewm3_root
}

_dhewm3_cvars() {
    local entry name rest
    local -a cvars=()
    _dhewm3_cvars_load
    for entry in $reply; do
        name=${entry%%$_dhewm3_sep*}
        rest=${entry#*$_dhewm3_sep*$_dhewm3_sep*$_dhewm3_sep}
        cvars+=("$name:${rest%%$_dhewm3_sep*}")
    done
    _describe -t cvars 'cvar' cvars
}

_dhewm3_value() {
    local cvar=$1 entry default kind desc
    case ${cvar:l} in
        fs_basepath|fs_savepath|fs_cdpath) _files -/; return ;;
        fs_game|fs_game_base) _dhewm3_mods; return ;;
    esac
    _dhewm3_cvars_load
    entry=${(M)reply:#$cvar$_dhewm3_sep*}
    [[ -n $entry ]] || { _message -e values "the value of $cvar"; return }
    local -a fields=("${(@ps:$_dhewm3_sep:)entry}")
    default=$fields[2] kind=$fields[3] desc=$fields[4]
    local -a values=("${(@ps:$_dhewm3_value_sep:)fields[5]}")
    values=(${values:#})
    if [[ $kind == map ]]; then
        _dhewm3_maps
    elif (( $#values )); then
        _describe -V -t values "$cvar (default ${default:-empty})" values
    else
        _message -e values "$cvar (default ${default:-empty}): $desc"
    fi
}

_dhewm3() {
    local REPLY _dhewm3_root
    local -i at
    custom_completion_root dev/cpp/dhewm3 ${=_dhewm3_markers} || { _default; return }
    _dhewm3_root=$REPLY
    # the + command that the word belongs to
    for (( at = CURRENT - 1; at > 1; at-- )); do
        [[ $words[at] == +* ]] && break
    done
    if [[ $PREFIX != [+-]* ]] && (( at > 1 )); then
        case ${words[at]:l}:$(( CURRENT - at )) in
            +set:1|+seta:1|+sets:1|+setu:1|+reset:1|+toggle:1) _dhewm3_cvars; return ;;
            +set:2|+seta:2|+sets:2|+setu:2) _dhewm3_value $words[at+1]; return ;;
            +map:1|+devmap:1) _dhewm3_maps; return ;;
            +connect:1) _message -e hosts 'host[:port] (the default port is 27666)'; return ;;
            +exec:1) _message -e configs 'a .cfg in base/ or the mod dir'; return ;;
            +playdemo:1|+timedemo:1) _message -e demos 'a demo in demos/'; return ;;
        esac
    fi
    if [[ $PREFIX == -* ]]; then
        _arguments '(- *)'{-h,--help,-help}'[print the help and exit]'
        return
    fi
    local -a commands=(
        '+set:set a cvar' '+seta:set a cvar and save it in the config' '+map:start on a map'
        '+devmap:start on a map with cheats' '+exec:run a .cfg' '+connect:connect to a server'
        '+disconnect:go straight to the main menu, no logo video' '+playdemo:play a demo'
        '+timedemo:play a demo as fast as possible' '+quit:quit after the commands before it'
    )
    _describe -V -t commands 'console command' commands
}
custom_completion_register _dhewm3 dhewm3 dhewm3ded
