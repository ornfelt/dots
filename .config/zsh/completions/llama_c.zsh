# llama2.c and llama3.2.c ({code_root_dir}/code/ml, the forks): run and runq, the C inference programs
# (run.c / runq.c: the checkpoint, then -x value pairs; common names, so only an exe in one of the
# clones), and the scripts that take nanoGPT's configurator.py overrides, train.py and sample.py:
# --key=value for each global the script sets before it runs configurator.py (read from the source
# with python's ast, never run), and config files. The ports of the same programs in dev/x/utils/ai
# share run.c's parser: utils_ai.zsh has it (_utils_llama_run). export.py, tinystories.py and
# tokenizer.py use argparse (_repos.zsh).
#
#   ./run <Tab>                         the checkpoints of the clone
#   ./run stories15M.bin -m <Tab>       generate, chat
#   python train.py --<Tab>             --batch_size=, --dim=, ... (the default as the description)
#   python sample.py --temperature=<Tab>

typeset -g _llama_c_clones='llama2.c|llama3.2.c'

# REPLY = the clone the path is in (llama2.c or llama3.2.c), returns 1 outside them
_llama_c_clone() {
    local path=${1:A}
    [[ $path == */(${~_llama_c_clones})/* ]] || return 1
    REPLY=${${path%/*}:t}
    [[ -f ${path:h}/run.c ]]
}

_llama_c_run_launch() {
    local exe=${words[1]/#(\~|\$HOME)/$HOME} REPLY
    [[ $exe == */* ]] || exe=${commands[$exe]}
    [[ -n $exe ]] && _llama_c_clone $exe || return 1
    _utils_llama_run $REPLY
    return 0
}
custom_completion_launcher _llama_c_run_launch run runq

# reply = key\x1fdefault\x1fcomment for the plain globals (int, float, bool, str) set above the
# exec(open('configurator.py')...) line
_llama_c_config_read() {
    reply=("${(@f)$(python3 -I - $1 <<'EOF'
import ast, sys
src = open(sys.argv[1], encoding='utf-8', errors='replace').read()
lines = src.splitlines()
stop = next((i for i, l in enumerate(lines) if 'configurator.py' in l and 'exec' in l), len(lines))
try:
    tree = ast.parse('\n'.join(lines[:stop]))
except SyntaxError:
    sys.exit()
for node in tree.body:
    if isinstance(node, ast.Assign) and len(node.targets) == 1 and isinstance(node.targets[0], ast.Name):
        key = node.targets[0].id
        if key.startswith('_'):
            continue
        try:
            value = ast.literal_eval(node.value)
        except ValueError:
            continue
        if type(value) not in (int, float, bool, str):
            continue
        line = lines[node.lineno - 1]
        comment = line.split('#', 1)[1].strip() if '#' in line[node.value.end_col_offset:] else ''
        print('\x1f'.join((key, repr(value), comment.replace('\n', ' '))))
EOF
)}")
}

_llama_c_config() {
    local script=$1 entry key
    local -a reply names=()
    local -A defaults=()
    custom_completion_cached "llama.c config $script" $script -- _llama_c_config_read $script
    for entry in $reply; do
        local -a fields=("${(@ps:\x1f:)entry}")
        defaults[$fields[1]]=$fields[2]
        names+=("--${fields[1]//:/\\:}=:${fields[2]//:/\\:}${fields[3]:+ - ${fields[3]//:/\\:}}")
    done
    if [[ $PREFIX == --*=* ]]; then
        key=${${PREFIX%%=*}#--}
        compset -P 1 '*='
        case $defaults[$key] in
            True|False) _wanted values expl $key compadd True False ;;
            \'*) [[ $key == (checkpoint|tokenizer|*_dir|*_path) ]] && _files || _message -e values "$key, a string (default ${defaults[$key]})" ;;
            *) _message -e values "$key (default ${defaults[$key]})" ;;
        esac
        return
    fi
    if [[ $PREFIX == -* ]]; then
        _describe -t settings 'override' names -S ''
    else
        _files -g '*.py(-.)'
    fi
}

_llama_c_python_launch() {
    local REPLY
    local -i at
    for (( at = 2; at < CURRENT; at++ )); do
        [[ $words[at] == -* ]] || break
    done
    (( at < CURRENT )) || return 1
    _script_completion_path $words[at] 1
    local script=$REPLY
    [[ -r $script ]] && _llama_c_clone $script || return 1
    [[ "$(<$script)" == *exec\(open\(?configurator.py* ]] || return 1
    _llama_c_config $script
    return 0
}
custom_completion_launcher _llama_c_python_launch python python3
