# OpenMW ({code_root_dir}/code/cpp/openmw): openmw and its tools, whose boost program_options are
# read from each app's source (addOption("name,s", bpo::value<T>()..., "help"), with
# ConfigurationManager::addCommonOptions' --config / --replace / --user-data / --resources where the
# app adds them; hidden options left out), parsed with python, never run. bsatool's and esmtool's
# modes come from their `mode == "x"` checks. The names are OpenMW's own: they complete anywhere, the
# source found by its markers (from the exe in a build dir) or as the clone.
#
#   openmw --<Tab>                       the options
#   openmw --content <Tab>               .esm / .esp / .omwaddon / .omwscripts files
#   openmw-navmeshtool --<Tab>           its options; bsatool <Tab>: list, extract, ...
#   esmtool dump -<Tab>                  its options, short ones too

typeset -g _openmw_markers='apps/openmw/options.cpp components/files/configurationmanager.cpp'
typeset -g _openmw_common=components/files/configurationmanager.cpp
typeset -gA _openmw_sources=(
    openmw "apps/openmw/options.cpp $_openmw_common"
    openmw-navmeshtool "apps/navmeshtool/main.cpp $_openmw_common"
    openmw-bulletobjecttool "apps/bulletobjecttool/main.cpp $_openmw_common"
    openmw-essimporter "apps/essimporter/main.cpp $_openmw_common"
    openmw-cs "apps/opencs/editor.cpp $_openmw_common"
    openmw-launcher "apps/launcher/main.cpp $_openmw_common"
    openmw-wizard "apps/wizard/main.cpp $_openmw_common"
    openmw-iniimporter apps/mwiniimporter/main.cpp
    bsatool apps/bsatool/bsatool.cpp
    esmtool apps/esmtool/esmtool.cpp
    niftest apps/niftest/niftest.cpp
)

# prints opt|<long>|<short>|<kind: flag, value, list>|<type>|<help> per addOption, mode|<name>
_openmw_options_py() {
    python3 -I -S - "$@" 2>/dev/null <<'PY'
import re, sys

STRING = r'"(?:[^"\\]|\\.)*"'

def call_args(text, start):
    """The top-level args of the call whose '(' ends at start."""
    args, depth, cur, i = [], 1, '', start
    while i < len(text) and depth:
        c = text[i]
        if c == '"':
            m = re.match(STRING, text[i:])
            cur += m.group(0)
            i += len(m.group(0))
            continue
        if c in '(<{':
            depth += 1
        elif c in ')>}':
            depth -= 1
            if not depth:
                break
        if c == ',' and depth == 1:
            args.append(cur.strip())
            cur = ''
        else:
            cur += c
        i += 1
    args.append(cur.strip())
    return args

def strings(arg):
    return ''.join(m[1:-1] for m in re.findall(STRING, arg))

for path in sys.argv[1:]:
    try:
        text = open(path, encoding='utf-8', errors='replace').read()
    except OSError:
        continue
    for m in re.finditer(r'\baddOption\s*\(', text):
        args = call_args(text, m.end())
        if not args or not args[0].startswith('"'):
            continue
        names = strings(args[0]).split(',')
        value = next((a for a in args[1:] if 'value<' in a), '')
        help_arg = args[-1] if len(args) > 1 and re.fullmatch(r'(\s*' + STRING + r'\s*)+', args[-1]) else ''
        help_text = re.sub(r'\s+', ' ', strings(help_arg).replace('\\n', ' ').replace('\\"', '"')).strip()
        if not value or 'implicit_value' in value:
            kind = 'flag'
        elif 'multitoken' in value or 'Container' in value or 'vector' in value.lower():
            kind = 'list'
        else:
            kind = 'value'
        type_name = re.search(r'value<\s*([\w:]+)', value)
        type_name = type_name.group(1).split('::')[-1] if type_name else ''
        print('opt|%s|%s|%s|%s|%s' % (names[0], names[1] if len(names) > 1 else '', kind, type_name,
                                     help_text.replace('|', '/')))
    for mode in sorted(set(re.findall(r'\bmode\s*==\s*"(\w+)"', text))):
        print('mode|' + mode)
PY
}

_openmw_options_read() {
    reply=("${(@f)$(_openmw_options_py "$@")}")
}

# the value of an option, by its name and type
_openmw_value() {
    local name=$1 type=$2
    case $name in
        content|groundcover) _files -g '*.(esm|esp|omwaddon|omwscripts|ESM|ESP)(-.)' ;;
        fallback-archive|archives) _files -g '*.(bsa|BSA|ba2)(-.)' ;;
        encoding) _values 'encoding' 'win1250[Central and Eastern European]' 'win1251[Cyrillic]' 'win1252[Western European (default)]' ;;
        load-savegame|output) _files ;;
        mwsave) _files -g '*.ess(-.)' ;;
        ini) _files -g '*.ini(-.)' ;;
        cfg) _files -g '*.cfg(-.)' ;;
        replace) _values 'setting whose values replace, not append' config data data-local content groundcover fallback-archive fallback encoding ;;
        game-format) _values 'game format' 'TES3[Morrowind]' 'TES4[Oblivion]' 'FO3[Fallout 3]' 'FNV[Fallout: New Vegas]' 'TES5[Skyrim]' 'FO4[Fallout 4]' ;;
        start) _message -e cells 'the cell to start in' ;;
        threads) _values 'threads' 1 2 4 8 ;;
        *)
            if [[ $type == *Path* || $name == (data|data-local|user-data|resources|config) ]]; then
                _files -/
            else
                _message -e values "the value of --$name"
            fi ;;
    esac
}

_openmw() {
    local REPLY exe=${words[1]:t}
    custom_completion_root code/cpp/openmw ${=_openmw_markers} \
        || { _message 'the openmw source (for the options) not found'; return 1 }
    local root=$REPLY
    local -a files=($root/${^=_openmw_sources[$exe]}) reply specs=() modes=()
    custom_completion_cached "openmw options $exe $root" $files -- _openmw_options_read $files
    local entry long short kind type help action
    for entry in $reply; do
        if [[ $entry == mode\|* ]]; then
            modes+=(${entry#mode|})
            continue
        fi
        IFS='|' read -r _ long short kind type help <<< "$entry"
        [[ $long == input-file ]] && continue
        help=${${help:-$long}//[\[\]]/}
        help=${help//:/\\:}
        action=
        [[ $kind != flag ]] && action=": ${long}: _openmw_value ${long} ${type}"
        if [[ $kind == list ]]; then
            specs+=("*--${long}=[${help}]${action}")
            [[ -n $short ]] && specs+=("*-${short}+[${help}]${action}")
        elif [[ -n $short ]]; then
            [[ -n $action ]] && specs+=("(-${short} --${long})"{-${short}+,--${long}=}"[${help}]${action}") \
                || specs+=("(-${short} --${long})"{-${short},--${long}}"[${help}]")
        else
            [[ -n $action ]] && specs+=("--${long}=[${help}]${action}") || specs+=("--${long}[${help}]")
        fi
    done
    if (( $#modes )); then
        specs+=("1:mode:(${(j: :)modes})" '*:input file:_files')
    else
        specs+=('*:input file:_files')
    fi
    _arguments -s $specs
}
custom_completion_register _openmw ${(k)_openmw_sources}
