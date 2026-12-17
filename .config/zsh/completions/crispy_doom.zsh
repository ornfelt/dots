# crispy-doom, crispy-heretic, crispy-hexen, crispy-strife ({code_root_dir}/dev/cpp/crispy-doom, the
# fork): their parameters are read from the //! doc comments of src/*.c and src/<game>/*.c, as the
# project's man/docgen reads them for the man pages (the @game and @platform tags kept, read with
# python, never run), so new ones need no edit here. Values: the lists the docs give ("Valid values
# are ...", "0=fighter, ..."), the file types of man/bash-completion/*.template.in, a few by hand.
# crispy-setup (and crispy-<game>-setup) and crispy-server take the few options of their man
# templates (man/setup.template, man/server.template) and of src/setup.
#
#   crispy-doom -<Tab>                 the parameters of Doom, with the first line of their docs
#   crispy-doom -iwad <Tab>            the .wad files
#   crispy-doom -file a.wad <Tab>      more .wad files (-file takes any number), or a parameter
#   crispy-hexen -class <Tab>          0 fighter, 1 cleric, 2 mage, 3 pig
#   crispy-doom -gameversion <Tab>     1.2, 1.5, ..., chex
#
# run_crispy_doom.sh (.crispy) takes no args.

typeset -g _crispy_markers='src/doom/d_main.c man/docgen'
typeset -g _crispy_sep=$'\x1f'

# reply = <param>\x1f<arg spec>\x1f<first sentence of the docs>\x1f<values>, for the game $2 of the
# checkout $1: docgen's rules (a //! block, then the first code line names the parameter)
_crispy_params_read() {
    reply=("${(@f)$(python3 -I - $1 $2 <<'EOF'
import glob, os, re, sys
root, game = sys.argv[1], sys.argv[2]
SEP = '\x1f'
seen = {}
for d in ('src', 'src/' + game):
    for fn in sorted(glob.glob(os.path.join(root, d, '*.c'))):
        param = None
        waiting = False
        try:
            lines = open(fn, encoding='utf-8', errors='replace').read().splitlines()
        except OSError:
            continue
        for line in lines:
            if not line.strip():
                continue
            if param is not None:
                if not re.match(r'\s*//', line):
                    waiting = True
                if waiting:
                    m = re.search(r'(M_CheckParm(WithArgs)?|M_ParmExists)?\s*\(\s*"(-.*?)"', line)
                    if (m and (not param['games'] or game in param['games'])
                            and not param['platform'] and m.group(3) not in seen):
                        seen[m.group(3)] = (param['arg'], ' '.join(param['text'].split()))
                    param = None
                else:
                    t = re.sub(r'^\s*//\s*', '', line, count=1).strip()
                    a = re.match(r'@(\S+)\s*(.*)', t)
                    if a:
                        if a.group(1) == 'arg':
                            param['arg'] = a.group(2)
                        elif a.group(1) == 'game':
                            param['games'] = a.group(2).split()
                        elif a.group(1) == 'platform':
                            param['platform'] = a.group(2)
                    else:
                        param['text'] += ' ' + t
            if '//!' in line and '@begin_config_file' not in line:
                param = {'arg': '', 'games': None, 'platform': None, 'text': ''}
                waiting = False
for name, (arg, text) in sorted(seen.items()):
    values = []
    m = re.search(r'[Vv]alid values are:?(.*)', text)
    if m:
        values = re.findall(r'"([^"]+)"', m.group(1))
    m = re.search(r'[Ss]upported versions are:\s*([^.]*(?:\.\d[^.]*)*)\.', text)
    if not values and m:
        values = [v.strip() for v in m.group(1).split(',') if v.strip()]
    if not values:
        values = ['%s:%s' % p for p in re.findall(r'\b(\d+)=(\w+)', text)]
    m = re.search(r'\((\d+)-(\d+)\)', text)
    if not values and m and int(m.group(2)) - int(m.group(1)) < 10:
        values = [str(v) for v in range(int(m.group(1)), int(m.group(2)) + 1)]
    first = re.split(r'(?<=[a-z0-9)])\.\s', text, maxsplit=1)[0].rstrip('.')
    print(SEP.join((name, arg, first, ' '.join(values))))
EOF
)}")
}

# REPLY = the checkout: the exe's dir, a path on the line or the cwd, else {code_root_dir}/dev/cpp
_crispy_root() {
    custom_completion_root dev/cpp/crispy-doom ${=_crispy_markers}
}

# the value of the parameter $2 of game $1, the doc's values in $3, its arg spec in $4
_crispy_value() {
    local game=$1 param=$2 spec=$4
    local -a values=(${=3})
    case $param in
        -config|-extraconfig) _files -g '*.cfg(-.)' ;;
        -file|-iwad|-aa|-af|-as|-merge|-nwtmerge) _files -g '*.(#i)wad(-.)' ;;
        -playdemo|-timedemo) _files -g '*.(#i)lmp(-.)' ;;
        -deh)
            case $game in
                heretic) _files -g '*.(#i)hhe(-.)' ;;
                strife) _files -g '*.(#i)seh(-.)' ;;
                *) _files -g '*.(#i)(bex|deh)(-.)' ;;
            esac ;;
        -response|-dumpsubstconfig|-lumpdump|-mergedump|-statdump) _files ;;
        -savedir|-scripts) _files -/ ;;
        -record) _message -e demos 'demo name (written as <name>.lmp)' ;;
        -skill)
            values=('0:no monsters' '1:easiest' '2:easy' '3:medium' '4:hard' '5:hardest')
            _describe -t values 'skill' values ;;
        -hhever) _wanted values expl 'HHE version' compadd 1.0 1.2 1.3 ;;
        -geometry) _gfx_resolutions ;;
        *)
            if (( $#values )); then
                _describe -t values "${spec:-value}" values
            else
                _message -e values "${spec:-value}"
            fi ;;
    esac
}

# the number of values the arg spec takes: <files> any, [<x> <y> | <xy>] up to 2, <x> <y> 2, x 1
_crispy_nargs() {
    local spec=$1
    if [[ $spec == *'<files>'* ]]; then REPLY=99
    elif [[ -z $spec ]]; then REPLY=0
    else
        spec=${${spec#\[}%%\|*}
        local -a tokens=(${=spec})
        REPLY=$#tokens
    fi
}

_crispy_game() {
    local REPLY game=${${words[1]:t}#crispy-}
    _crispy_root || { _default; return }
    local root=$REPLY
    custom_completion_cached "crispy params $root $game" $root/src/*.c(N) $root/src/$game/*.c(N) -- \
        _crispy_params_read $root $game
    local -A specs=() values=()
    local -a params=()
    local entry name rest
    for entry in $reply; do
        name=${entry%%$_crispy_sep*}
        rest=${entry#*$_crispy_sep}
        specs[$name]=${rest%%$_crispy_sep*}
        rest=${rest#*$_crispy_sep}
        values[$name]=${rest#*$_crispy_sep}
        rest=${rest%%$_crispy_sep*}
        params+=("$name:${${specs[$name]:+${specs[$name]} }//:/\\:}$rest")
    done
    # the last parameter before the cursor, and how many values it has got
    local -i at
    for (( at = CURRENT - 1; at > 1; at-- )); do
        (( ${+specs[${words[at]}]} )) && break
    done
    if (( at > 1 )) && [[ $PREFIX != -* ]]; then
        _crispy_nargs ${specs[${words[at]}]}
        if (( CURRENT - at <= REPLY )); then
            _crispy_value $game ${words[at]} "${values[${words[at]}]}" "${specs[${words[at]}]}"
            return
        fi
    fi
    # @file.rsp: a response file
    if compset -P '@'; then
        _files
        return
    fi
    _describe -t params 'parameter' params
}

# crispy-setup, crispy-<game>-setup: man/setup.template and src/setup's own
_crispy_setup() {
    _arguments \
        '-game[the game to configure]:game:(doom heretic hexen strife)' \
        '-config[the main configuration file]:config:_files -g "*.cfg(-.)"' \
        '-extraconfig[the additional configuration file]:config:_files -g "*.cfg(-.)"' \
        '-response[load more args from a response file]:response file:_files'
}

# crispy-server: man/server.template
_crispy_server() {
    _arguments \
        '-ignoreversion[let clients of other versions connect]' \
        '-port[the UDP port (default 2342)]:port:(2342)' \
        '-privateserver[do not register with the global master server]' \
        '-servername[the name of the server]:name: ' \
        '-response[load more args from a response file]:response file:_files'
}

custom_completion_register _crispy_game crispy-doom crispy-heretic crispy-hexen crispy-strife
custom_completion_register _crispy_setup crispy-setup crispy-doom-setup crispy-heretic-setup crispy-hexen-setup crispy-strife-setup
custom_completion_register _crispy_server crispy-server
