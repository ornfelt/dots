# llama.cpp ({code_root_dir}/code/ml/llama.cpp): every llama-* tool that parses its args with
# common_params_parse (llama-cli, llama-server, llama-completion, llama-embedding, ...). Its options
# are read from common/arg.cpp (add_opt(common_arg({"-m", "--model"}, "FNAME", "help", ...)
# .set_examples({...}))) and kept to the ones its LLAMA_EXAMPLE_* gets, by llama.cpp's own rule
# (an example's options plus LLAMA_EXAMPLE_COMMON's, never its excludes); the example is the one
# that the tool's sources pass to common_params_parse, the tool found by `set(TARGET <exe>)` in the
# CMakeLists of tools/ and examples/. Parsed with python, never run. Tools with their own parser
# (llama-bench, llama-quantize, llama-gguf-split, ...) keep the shell's file completion. The source
# is found by its markers (from the exe in build/bin) or as the clone. .llama (llama.sh) is in
# help_scripts.zsh.
#
#   llama-cli -<Tab>                     the options of LLAMA_EXAMPLE_CLI and COMMON
#   llama-server -m <Tab>                .gguf files
#   llama-cli --chat-template <Tab>      the templates of src/llama-chat.cpp
#   llama-server --color <Tab>           the values in an option's hint ([on|off|auto])

typeset -g _llama_cpp_markers='common/arg.cpp include/llama.h'

_llama_cpp_options_py() {
    python3 -I -S - "$@" 2>/dev/null <<'PY'
import glob, os, re, sys

root, exe = sys.argv[1], sys.argv[2]
STRING = r'"(?:[^"\\]|\\.)*"'

def read(path):
    try:
        return open(path, encoding='utf-8', errors='replace').read()
    except OSError:
        return ''

def balanced(text, start, opening='(', closing=')'):
    """The text from start (just after the opening bracket) to its closing one."""
    depth, i = 1, start
    while i < len(text) and depth:
        c = text[i]
        if c == '"':
            m = re.match(STRING, text[i:])
            i += len(m.group(0)) if m else 1
            continue
        if text.startswith('//', i):
            i = text.find('\n', i)
            continue
        if text.startswith('/*', i):
            i = text.find('*/', i) + 2
            continue
        if c == "'":
            i += 3 if text[i + 1] != '\\' else 4
            continue
        if c in '({[':
            depth += 1
        elif c in ')}]':
            depth -= 1
        i += 1
    return text[start:i - 1]

def split_top(text):
    parts, depth, cur, i = [], 0, '', 0
    while i < len(text):
        c = text[i]
        if c == '"':
            m = re.match(STRING, text[i:])
            cur += m.group(0)
            i += len(m.group(0))
            continue
        if c in '({[':
            depth += 1
        elif c in ')}]':
            depth -= 1
        if c == ',' and depth == 0:
            parts.append(cur.strip())
            cur = ''
        else:
            cur += c
        i += 1
    if cur.strip():
        parts.append(cur.strip())
    return parts

def strings(text):
    return ''.join(m[1:-1] for m in re.findall(STRING, text))

# the example of the exe: the CMakeLists that sets TARGET to it, the sources of its add_executable,
# then every source of that dir
example = None
for cmake in glob.glob(os.path.join(root, 'tools', '**', 'CMakeLists.txt'), recursive=True) + \
        glob.glob(os.path.join(root, 'examples', '**', 'CMakeLists.txt'), recursive=True):
    text = read(cmake)
    m = re.search(r'set\s*\(\s*TARGET\s+' + re.escape(exe) + r'\s*\)\s*add_executable\s*\(\s*\$\{TARGET\}([^)]*)\)', text)
    if not m:
        continue
    folder = os.path.dirname(cmake)
    sources = [os.path.join(folder, s) for s in m.group(1).split() if s.endswith(('.cpp', '.c'))]
    for source in sources + sorted(glob.glob(os.path.join(folder, '*.cpp'))):
        hit = re.search(r'common_params_parse\s*\([^;]*?\b(LLAMA_EXAMPLE_\w+)', read(source))
        if hit:
            example = hit.group(1)
            break
    break
if not example:
    sys.exit(0)

text = read(os.path.join(root, 'common', 'arg.cpp'))
inherit = example != 'LLAMA_EXAMPLE_DOWNLOAD'
for m in re.finditer(r'\badd_opt\s*\(\s*common_arg\s*\(', text):
    whole = balanced(text, m.end() - len('common_arg(') + len('common_arg('))
    # whole is common_arg's args; the chain follows its closing paren inside add_opt(...)
    chain = balanced(text, text.index('(', m.start()) + 1)
    examples = set(re.findall(r'LLAMA_EXAMPLE_\w+', ''.join(re.findall(r'set_examples\s*\(\s*\{([^}]*)\}', chain)))) \
        or {'LLAMA_EXAMPLE_COMMON'}
    excludes = set(re.findall(r'LLAMA_EXAMPLE_\w+', ''.join(re.findall(r'set_excludes\s*\(\s*\{([^}]*)\}', chain))))
    if not (example in examples or (inherit and 'LLAMA_EXAMPLE_COMMON' in examples)) or example in excludes:
        continue
    args = split_top(whole)
    if not args or not args[0].startswith('{'):
        continue
    names = re.findall(STRING, args[0])
    rest = args[1:]
    negatives = []
    if rest and rest[0].startswith('{'):
        negatives = re.findall(STRING, rest[0])
        rest = rest[1:]
    rest = [a for a in rest if not a.startswith('[')]  # the handler lambda
    hint = ''
    if len(rest) >= 2 and re.fullmatch(STRING, rest[0]):
        hint = rest[0][1:-1]
        rest = rest[1:]
    # the first literal and those right after it ("a" "b"; not the other branch of a ?:)
    first = re.search(r'(?:' + STRING + r'\s*)+', rest[0]) if rest else None
    help_text = strings(first.group(0)).replace('\\"', '"') if first else ''
    help_text = re.sub(r'%[-0-9.]*[a-z]+', '…', help_text.split('\\n')[0]).replace('|', '/')
    print('%s|%s|%s|%s' % (' '.join(n[1:-1] for n in names), ' '.join(n[1:-1] for n in negatives),
                           hint.replace('|', '/'), help_text.strip()))
PY
}

_llama_cpp_options_read() {
    reply=("${(@f)$(_llama_cpp_options_py "$@")}")
    reply=(${reply:#})
}

# reply = the template names of LLM_CHAT_TEMPLATES in src/llama-chat.cpp
_llama_cpp_templates_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^[[:space:]]*\{[[:space:]]*"([a-z0-9._-]+)",[[:space:]]*LLM_CHAT_TEMPLATE_' ]] && reply+=($match[1])
    done
}

# the value of an option: its names, then its hint
_llama_cpp_value() {
    local names=$1 hint=$2
    local -a values
    case " $names " in
        *' --model '*|*' --model-draft '*|*' --mmproj '*|*' --model-vocoder '*|*' --lora '*|*' --control-vector '*)
            _files -g '*.gguf(-.)'; return ;;
        *' --chat-template '*)
            local file=$_llama_cpp_root/src/llama-chat.cpp
            local -a reply
            custom_completion_cached "llama.cpp templates $file" $file -- _llama_cpp_templates_read $file
            _wanted templates expl 'chat template' compadd -a reply
            return ;;
        *' --host '*) _values 'host' 127.0.0.1 0.0.0.0 localhost; return ;;
        *' --port '*) _values 'port' 8080; return ;;
    esac
    # [on|off|auto], {a,b}, <a|b>: the choices in the hint
    if [[ $hint != *..* && $hint =~ '^[[{<(]?([a-z0-9_-]+([/,][a-z0-9_-]+)+)[]}>)]?$' ]]; then
        values=(${(s:/:)${match[1]//,//}})
        _wanted values expl "${names##* }" compadd -a values
    elif [[ $hint == (FNAME|FILE|PATH|*_FILE|*FNAME*) ]]; then
        _files
    elif [[ $hint == (DIR|*_DIR|DIRECTORY) ]]; then
        _files -/
    else
        _message -e values "${hint:-value}"
    fi
}

_llama_cpp() {
    local _llama_cpp_root exe=${words[1]:t}
    local REPLY
    custom_completion_root code/ml/llama.cpp ${=_llama_cpp_markers} || return 1
    _llama_cpp_root=$REPLY
    local arg_cpp=$REPLY/common/arg.cpp key="llama.cpp options $exe $REPLY"
    local -a reply specs=()
    custom_completion_cached $key $arg_cpp $REPLY/tools $REPLY/examples -- _llama_cpp_options_read $REPLY $exe
    (( $#reply )) || return 1
    local entry names negatives hint help name all action
    for entry in $reply; do
        IFS='|' read -r names negatives hint help <<< "$entry"
        help=${${help:-${names##* }}//[\[\]:\\]/}
        all="${names} ${negatives}"
        action=
        [[ -n $hint ]] && action=": ${hint//[\[\]:]/}: _llama_cpp_value ${(q)names} ${(q)hint}"
        for name in ${=names}; do
            specs+=("($all)${name}[${help}]${action}")
        done
        for name in ${=negatives}; do
            specs+=("($all)${name}[the opposite of ${names##* }]")
        done
    done
    _arguments -S $specs
    return 0
}

_llama_cpp_launch() {
    [[ ${words[1]:t} == llama-* ]] || return 1
    _llama_cpp
}
custom_completion_launcher -p _llama_cpp_launch 'llama-*'
