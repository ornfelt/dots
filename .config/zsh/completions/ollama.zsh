# ollama ({code_root_dir}/code/ml/ollama): its cobra commands and flags, read from cmd/*.go and
# cmd/launch/*.go (&cobra.Command{Use: ..., Short: ..., Aliases: ..., Hidden: ...}, x.Flags().Bool /
# StringP / StringVarP ..., AddCommand) with python, never run; ollama turns cobra's own completion
# command off. Model names are the local ones ($OLLAMA_MODELS, else ~/.ollama/models: its
# manifests), the launch integrations come from cmd/launch/registry.go. As the exe (the source found
# by its markers from the exe, else the clone) and as go run . in the checkout.
#
#   ollama <Tab>                         serve, create, show, run, ..., launch
#   ollama run <Tab>                     the local models; ollama run -<Tab>: its flags
#   ollama launch <Tab>                  claude, codex, opencode, ...

typeset -g _ollama_markers='cmd/cmd.go cmd/launch/launch.go envconfig/config.go'

_ollama_cobra_py() {
    python3 -I -S - "$@" 2>/dev/null <<'PY'
import glob, os, re, sys

root = sys.argv[1]
STRING = r'"(?:[^"\\]|\\.)*"|`[^`]*`'
FLAG = re.compile(r'(\w+)\.(Persistent)?Flags\(\)\.(Bool|String|Int|Int64|Int32|Uint|Float64|Float32|Duration|'
                  r'StringSlice|StringArray|IntSlice|Count)(Var)?(P)?\(')

def unquote(s):
    return s[1:-1].replace('\\"', '"')

def block(text, start, opening, closing):
    depth, i = 1, start
    while i < len(text) and depth:
        c = text[i]
        if c in '"`':
            m = re.match(STRING, text[i:])
            i += len(m.group(0)) if m else 1
            continue
        if text.startswith('//', i):
            i = text.find('\n', i)
            continue
        if c == opening:
            depth += 1
        elif c == closing:
            depth -= 1
        i += 1
    return text[start:i - 1]

def split_top(text):
    parts, depth, cur, i = [], 0, '', 0
    while i < len(text):
        c = text[i]
        if c in '"`':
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

cmds, funcs, children, flags = {}, {}, {}, []
for path in sorted(glob.glob(os.path.join(root, 'cmd', '*.go')) + glob.glob(os.path.join(root, 'cmd', 'launch', '*.go'))):
    if path.endswith('_test.go'):
        continue
    text = open(path, encoding='utf-8', errors='replace').read()
    for fm in re.finditer(r'^func (?:\([^)]*\)\s*)?(\w+)\([^{]*\{', text, re.M):
        body = block(text, fm.end(), '{', '}')
        scope = fm.group(1)
        first = None
        for cm in re.finditer(r'(\w+)\s*:?=\s*&cobra\.Command\{', body):
            key = scope + '.' + cm.group(1)
            fields = block(body, cm.end(), '{', '}')
            def field(name):
                m = re.search(r'\b' + name + r':\s*(' + STRING + ')', fields)
                return unquote(m.group(1)) if m else ''
            aliases = re.search(r'\bAliases:\s*\[\]string\{([^}]*)\}', fields)
            cmds[key] = {
                'use': field('Use').split(' ')[0], 'short': field('Short'),
                'aliases': [unquote(a) for a in re.findall(STRING, aliases.group(1))] if aliases else [],
                'hidden': bool(re.search(r'\bHidden:\s*true', fields)),
            }
            first = first or key
        if first:
            funcs[scope] = first
        for am in re.finditer(r'(\w+)\.AddCommand\(', body):
            parent = scope + '.' + am.group(1)
            for arg in split_top(block(body, am.end(), '(', ')')):
                call = re.match(r'(?:\w+\.)?(\w+)\(', arg)
                children.setdefault(parent, []).append(('func:' + call.group(1)) if call else scope + '.' + arg)
        for flm in FLAG.finditer(body):
            args = split_top(block(body, flm.end(), '(', ')'))
            if flm.group(4):
                args = args[1:]
            names = [unquote(a) for a in args if re.fullmatch(STRING, a)]
            if not names:
                continue
            short = names[1] if flm.group(5) and len(names) > 1 else ''
            kind = 'flag' if flm.group(3) in ('Bool', 'Count') else \
                ('list' if flm.group(3).endswith(('Slice', 'Array')) else 'value')
            flags.append((scope + '.' + flm.group(1), bool(flm.group(2)), names[0], short, kind,
                          names[-1] if len(names) > (2 if short else 1) else ''))

def resolve(ref):
    return funcs.get(ref[5:]) if ref.startswith('func:') else ref

# the root: a command no AddCommand names
named = {resolve(c) for kids in children.values() for c in kids}
roots = [k for k in cmds if k in children and k not in named]
out = []
def walk(key, path, inherited):
    c = cmds[key]
    out.append('cmd|%s|%s|%s|%s' % (path, ' '.join(c['aliases']), 'hidden' if c['hidden'] else '',
                                     c['short'].replace('|', '/')))
    own = [f for f in flags if f[0] == key]
    for f in own + inherited:
        out.append('flag|%s|%s|%s|%s|%s' % (path, f[2], f[3], f[4], f[5].replace('|', '/').split('\n')[0]))
    for ref in children.get(key, []):
        kid = resolve(ref)
        if kid in cmds:
            walk(kid, (path + ' ' + cmds[kid]['use']).strip(), inherited + [f for f in own if f[1]])
for key in roots[:1]:
    walk(key, '', [])
print('\n'.join(out))
PY
}

_ollama_cobra_read() {
    reply=("${(@f)$(_ollama_cobra_py "$@")}")
    reply=(${reply:#})
}

# reply = name:tag of every manifest (registry.ollama.ai/library shortened to the name)
_ollama_models_read() {
    local file rel
    reply=()
    for file in $1/manifests/*/*/*/*(N.); do
        rel=${file#$1/manifests/}
        rel=${rel#registry.ollama.ai/}
        rel=${rel#library/}
        reply+=("${rel:h}:${rel:t}")
    done
}

_ollama_models() {
    local dir=${OLLAMA_MODELS:-$HOME/.ollama/models}
    local -a reply
    [[ -d $dir/manifests ]] || { _message -e models "model (none in $dir)"; return }
    custom_completion_cached "ollama models $dir" $dir/manifests -- _ollama_models_read $dir
    _wanted models expl 'model' compadd -a reply
}

# reply = the names (and aliases) of the integrations in cmd/launch/registry.go, but the hidden ones
_ollama_integrations_read() {
    local line name match mbegin mend hidden=0
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ '^[[:space:]]*Name:[[:space:]]*"([a-z0-9-]+)"' ]]; then
            [[ -n $name ]] && (( ! hidden )) && reply+=($name)
            name=$match[1] hidden=0
        elif [[ $line =~ '^[[:space:]]*Hidden:[[:space:]]*true' ]]; then
            hidden=1
        fi
    done
    [[ -n $name ]] && (( ! hidden )) && reply+=($name)
}

_ollama_value() {
    case $1 in
        file) _files ;;
        format) _values 'format' json ;;
        think) _values 'thinking' true false high medium low ;;
        runner) _values 'runner' mlx ggml llamacpp ;;
        keepalive) _values 'duration' 5m 30m 1h 0 -1 ;;
        model) _ollama_models ;;
        quantize|draft-quantize) _values 'level' q4_K_M q4_K_S q8_0 nvfp4 ;;
        combine) _ollama_models ;;
        lib-dir) _files -/ ;;
        *) _message -e values "the value of --$1" ;;
    esac
}

_ollama() {
    local REPLY
    custom_completion_root code/ml/ollama ${=_ollama_markers} || return 1
    local root=$REPLY
    local -a reply entries
    custom_completion_cached "ollama cobra $root" $root/cmd $root/cmd/launch -- _ollama_cobra_read $root
    entries=($reply)
    (( $#entries )) || return 1
    # the command path: the words that name subcommands, aliases mapped to their names
    local cmdpath= word entry cpath aliases
    local -i i at=1
    for (( i = 2; i < CURRENT; i++ )); do
        word=$words[i]
        [[ $word == -* ]] && continue
        for entry in ${(M)entries:#cmd\|*}; do
            IFS='|' read -r _ cpath aliases _ _ <<< "$entry"
            [[ $cpath == ${cmdpath:+$cmdpath }* && ${cpath#${cmdpath:+$cmdpath }} != *' '* ]] || continue
            if [[ ${cpath##* } == $word || " $aliases " == *" $word "* ]]; then
                cmdpath=$cpath at=$i
                continue 2
            fi
        done
        break
    done
    local -a specs=() subs=()
    local hidden short long kind help action rep
    for entry in ${(M)entries:#flag\|${cmdpath}\|*}; do
        IFS='|' read -r _ _ long short kind help <<< "$entry"
        help=${${help:-$long}//[\[\]:\\]/}
        action= rep=
        [[ $kind != flag ]] && action=": ${long}: _ollama_value ${long}"
        [[ $kind == list ]] && rep='*'
        if [[ -n $short && -n $action ]]; then
            specs+=("${rep:-(-${short} --${long})}"{-${short}+,--${long}=}"[${help}]${action}")
        elif [[ -n $short ]]; then
            specs+=("(-${short} --${long})"{-${short},--${long}}"[${help}]")
        elif [[ -n $action ]]; then
            specs+=("${rep}--${long}=[${help}]${action}")
        else
            specs+=("--${long}[${help}]")
        fi
    done
    specs+=('(- *)'{-h,--help}'[help for the command]')
    for entry in ${(M)entries:#cmd\|${cmdpath:+$cmdpath }*}; do
        IFS='|' read -r _ cpath aliases hidden help <<< "$entry"
        [[ $cpath == $cmdpath || ${cpath#${cmdpath:+$cmdpath }} == *' '* || -n $hidden ]] && continue
        subs+=("${cpath##* }:${help//:/\\:}")
    done
    if (( $#subs )) && [[ $PREFIX != -* ]]; then
        _describe -t commands 'command' subs
        return 0
    fi
    case $cmdpath in
        run|show|stop|push|rm|cp|create|pull) specs+=('*: :_ollama_models') ;;
        launch)
            local file=$root/cmd/launch/registry.go
            custom_completion_cached "ollama integrations $file" $file -- _ollama_integrations_read $file
            local -a integrations=($reply)
            specs+=("1:integration:(${integrations})") ;;
    esac
    # the subcommand is the first word, so its positionals count from 1
    shift $(( at - 1 )) words
    (( CURRENT -= at - 1 ))
    _arguments -s $specs
    return 0
}
custom_completion_register _ollama ollama

_ollama_launch() {
    local REPLY
    custom_completion_root -m code/ml/ollama ${=_ollama_markers} || return 1
    _runner_go $REPLY _ollama
}
custom_completion_launcher _ollama_launch go
