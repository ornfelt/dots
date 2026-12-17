# simc, SimulationCraft ({code_root_dir}/dev/cpp/simc, the fork, and dev/cpp/simc_wotlk, the old one
# for WotLK, which builds a simc too): name=value words and .simc profile files, in any order. The
# checkout is found from the exe, a path on the line or the cwd, else dev/cpp/simc. The options are
# read from the add_option( opt_*( "name", ... ) ) calls of engine/'s create_options() functions (the
# sim's, the player's, each class module's), in simc_wotlk from the { "name", OPT_* } tables of its
# get_options() (with python, never run), so new ones need no edit here: the sim's always, the
# player's and a class's once an actor of that class (warrior=name, ...) is on the line. Values: 0 / 1
# for the bools, the names of the util fight style, race, role and position tables, files for the
# report outputs. .simc cds into the build dir.
#
#   simc <Tab>                              the profiles (*.simc) and the sim's options
#   simc fight_style=<Tab>                  Patchwerk, HecticAddCleave, ...
#   simc warrior=Me race=<Tab>              the races
#   simc warrior=Me <Tab>                   the player's and the warrior module's options too
#   simc html=<Tab>                         the files

typeset -g _simc_sep=$'\x1f'

# reply = opt\x1f<name>\x1f<kind>\x1f<scope: sim, player or a class>, and
#         values\x1f<option>\x1f<name> <name> ... for the options that util.cpp has a table of
_simc_options_read() {
    reply=("${(@f)$(python3 -I - $1 <<'EOF'
import os, re, sys
eng = os.path.join(sys.argv[1], 'engine')
SEP = '\x1f'
OLD_KINDS = {'INT': 'int', 'FLT': 'float', 'BOOL': 'bool', 'STRING': 'string', 'CHARP': 'string',
             'FUNC': 'func', 'APPEND': 'append', 'LIST': 'list'}

def read(path):
    try:
        return open(path, encoding='utf-8', errors='replace').read()
    except OSError:
        return ''

def bodies(src):
    # the bodies of create_options() (simc now) and get_options() (the old simc)
    for m in re.finditer(r'::(?:create_options|get_options)\s*\([^)]*\)\s*(?:override\s*)?\{', src):
        depth, i = 1, m.end()
        while depth and i < len(src):
            depth += {'{': 1, '}': -1}.get(src[i], 0)
            i += 1
        yield src[m.end():i]

def options(path, scope):
    for body in bodies(read(path)):
        for kind, name in re.findall(r'\bopt_(\w+?)(?:_t)?\s*\(\s*"([\w.]+)"', body):
            if kind not in ('deprecated', 'obsoleted', 'disabled'):
                print(SEP.join(('opt', name, kind, scope)))
        for name, kind in re.findall(r'\{\s*"([\w.]+)"\s*,\s*OPT_(\w+)', body):
            if kind in OLD_KINDS:
                print(SEP.join(('opt', name, OLD_KINDS[kind], scope)))

if os.path.isdir(os.path.join(eng, 'sim')):
    for f in ('sim/sim.cpp', 'sim/scale_factor_control.cpp', 'sim/plot.cpp', 'sim/reforge_plot.cpp'):
        options(os.path.join(eng, f), 'sim')
    options(os.path.join(eng, 'player/player.cpp'), 'player')
    mods = os.path.join(eng, 'class_modules')
    for dp, dn, fn in os.walk(mods):
        for f in sorted(fn):
            if f.endswith('.cpp'):
                rel = os.path.relpath(os.path.join(dp, f), mods)
                scope = rel.split(os.sep)[0] if os.sep in rel else f[3:-4] if f.startswith('sc_') else f[:-4]
                options(os.path.join(dp, f), scope.replace('_', ''))
    util = read(os.path.join(eng, 'util/util.cpp'))
else:
    # the old simc: engine/sc_*.cpp, a file per class
    for f in ('sc_sim.cpp', 'sc_target.cpp', 'sc_scaling.cpp', 'sc_plot.cpp'):
        options(os.path.join(eng, f), 'sim')
    options(os.path.join(eng, 'sc_player.cpp'), 'player')
    for f in sorted(os.listdir(eng)):
        cls = f[3:-4]
        if f.startswith('sc_') and f.endswith('.cpp') and re.search(
                r'"' + cls + r'"\s*,\s*OPT_FUNC\s*,\s*\(\s*void\s*\*\s*\)\s*::parse_player', read(os.path.join(eng, 'sc_sim.cpp'))):
            options(os.path.join(eng, f), cls.replace('_', ''))
    util = read(os.path.join(eng, 'sc_util.cpp'))

for option, fn in (('fight_style', 'fight_style_string'), ('race', 'race_type_string'),
                   ('role', 'role_type_string'), ('position', 'position_type_string')):
    m = re.search(r'util(?:_t)?::' + fn + r'\s*\([^)]*\)\s*\{(.*?)\n\}', util, re.S)
    if m:
        names = [n for n in dict.fromkeys(re.findall(r'return\s+"(\w+)"', m.group(1))) if n != 'unknown']
        print(SEP.join(('values', option, ' '.join(names))))
EOF
)}")
}

# the checkouts: simc now, and the old one of WotLK, which builds a simc too
typeset -gA _simc_projects=(
    dev/cpp/simc 'engine/sim/sim.cpp engine/player/player.cpp'
    dev/cpp/simc_wotlk 'engine/sc_sim.cpp engine/sc_player.cpp'
)

_simc_load() {
    local REPLY custom_completion_found
    if ! custom_completion_project _simc_projects; then
        REPLY=${code_root_dir%/}/dev/cpp/simc
        [[ -d $REPLY/engine ]] || return 1
    fi
    local eng=$REPLY/engine
    custom_completion_cached "simc options $REPLY" $eng/sim/{sim,scale_factor_control,plot,reforge_plot}.cpp(N) \
        $eng/player/player.cpp(N) $eng/class_modules/**/*.cpp(N) $eng/util/util.cpp(N) $eng/sc_*.cpp(N) -- \
        _simc_options_read $REPLY
}

_simc_value() {
    local name=$1 kind=$2
    local -a values=(${=3})
    case $name in
        html|xml|json|json2|json3|output|save|save_*|*_file|reforge_plot_output_file) _files; return ;;
        threads) values=(0 1 2 4 8 16) ;;
        optimal_raid) values=(0 1) ;;
        iterations) values=(1000 10000 100000) ;;
        target_error) values=(0.1 0.05 0.2) ;;
        armory|guild) _message -e values 'region,server,name'; return ;;
        spec) _message -e values 'the specialization (fury, arms, ...)'; return ;;
    esac
    if (( ! $#values )) && [[ $kind == bool ]]; then
        values=(0 1)
    fi
    if (( $#values )); then
        _wanted values expl "the value of $name" compadd -a values
    elif [[ $kind == timespan ]]; then
        _message -e values "seconds for $name"
    else
        _message -e values "the value of $name ($kind)"
    fi
}

_simc() {
    local -a reply
    _simc_load || { _files; return }
    local entry kind scope
    local -A kinds=() values=()
    local -a scopes=(sim) names=()
    # the actors on the line bring the player's options and their class's
    local actor
    for actor in ${words[2,CURRENT-1]}; do
        [[ $actor == [a-z_]##=* ]] || continue
        actor=${actor%%=*}
        (( ${reply[(I)opt${_simc_sep}${actor}${_simc_sep}func${_simc_sep}sim]} )) || continue
        scopes+=(player ${actor//_/})
        [[ $actor == tank_dummy ]] && scopes+=(enemy)
    done
    for entry in $reply; do
        local -a fields=("${(@ps:$_simc_sep:)entry}")
        if [[ $fields[1] == values ]]; then
            values[$fields[2]]=$fields[3]
        elif (( ${scopes[(Ie)$fields[4]]} )); then
            kinds[$fields[2]]=$fields[3]
        fi
    done
    if [[ $PREFIX == *=* ]]; then
        local name=${PREFIX%%=*}
        compset -P 1 '*='
        _simc_value $name "${kinds[$name]}" "${values[$name]}"
        return
    fi
    for entry in ${(k)kinds}; do
        names+=("$entry=:${kinds[$entry]}")
    done
    _describe -t settings 'option' names -S ''
    _files -g '*.simc(-.)'
}
custom_completion_register _simc simc
