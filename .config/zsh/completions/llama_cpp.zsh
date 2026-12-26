# llama.cpp ({code_root_dir}/code/ml/llama.cpp): every llama-* tool that parses its args with
# common_params_parse (llama-cli, llama-server, llama-completion, llama-embedding, ...). Its options
# are read from common/arg.cpp (add_opt(common_arg({"-m", "--model"}, "FNAME", "help", ...)
# .set_examples({...}))) and kept to the ones its LLAMA_EXAMPLE_* gets, by llama.cpp's own rule
# (an example's options plus LLAMA_EXAMPLE_COMMON's, never its excludes); the example is the one
# that the tool's sources pass to common_params_parse, the tool found by `set(TARGET <exe>)` in the
# CMakeLists of tools/ and examples/. Parsed with python, never run. The tools with a parser of their
# own (llama-bench, llama-quantize, llama-gguf-split, ggml-rpc-server, ...) are at the end of this
# file. The source is found by its markers (from the exe in build/bin) or as the clone. .llama
# (llama.sh) is in help_scripts.zsh.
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
    # a tool that reads argv itself (lookup-merge) takes nothing from the other tools of its dir
    own = ''.join(read(s) for s in sources)
    for source in sources + ([] if 'argv[' in own else sorted(glob.glob(os.path.join(folder, '*.cpp')))):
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
        *' --cache-disk '*) _files -/; return ;;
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

# --- the tools with a parser of their own ---------------------------------------------------------
# Not common_params_parse: their options are written here from their sources (tools/llama-bench,
# tools/quantize, tools/gguf-split, tools/rpc, examples/gguf, gguf-hash, simple, simple-chat, lookup,
# convert-llama2c-to-ggml). The type lists are read from the clone:
#
#   llama-quantize model.gguf <Tab>              the types of QUANT_OPTIONS (tools/quantize), .gguf files
#   llama-quantize --tensor-type attn_q=<Tab>    the ggml types (ggml/src/ggml.c's type_traits)
#   llama-quantize --include-weights <Tab>       the tensor names of src/llama-arch.cpp
#   llama-bench -ctk q8_0,<Tab>                  the kv cache types (common/arg.cpp's kv_cache_types)
#
# llama-quantize, llama-gguf-split and llama-gguf-hash read options only up to the first word that
# does not start with --, so their -h / -c are not offered, and no option after a file.

# reply = <GGML_TYPE_ name>=<type name> of ggml.c's type_traits, the removed ones left out
_llama_cpp_ggml_types_read() {
    local line enum match mbegin mend
    reply=()
    for line in "${(@f)$(grep -E '^[[:space:]]*\[GGML_TYPE_[A-Z0-9_]+\][[:space:]]*=|\.type_name[[:space:]]*=' $1)}"; do
        if [[ $line =~ '\[GGML_TYPE_([A-Z0-9_]+)\]' ]]; then
            enum=$match[1]
        elif [[ -n $enum && $line =~ '"([A-Za-z0-9_]+)"' && $match[1] != REMOVED ]]; then
            reply+=("$enum=$match[1]")
            enum=
        fi
    done
}

# reply = the kv cache types: the GGML_TYPE_s of kv_cache_types in common/arg.cpp, by name
_llama_cpp_kv_types_read() {
    local line entry match mbegin mend
    local -A names
    _llama_cpp_ggml_types_read $1
    for entry in $reply; do
        names[${entry%%=*}]=${entry#*=}
    done
    reply=()
    for line in "${(@f)$(grep -m1 -A40 -E 'kv_cache_types[[:space:]]*=' $2)}"; do
        [[ $line == *'};'* ]] && break
        [[ $line =~ 'GGML_TYPE_([A-Z0-9_]+)' && -n ${names[$match[1]]} ]] && reply+=($names[$match[1]])
    done
}

# reply = <name>:<description> of QUANT_OPTIONS in tools/quantize/quantize.cpp
_llama_cpp_quant_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(grep -E '^[[:space:]]*\{[[:space:]]*"[A-Za-z0-9_]+",[[:space:]]*LLAMA_FTYPE_' $1)}"; do
        [[ $line =~ '"([A-Za-z0-9_]+)",[[:space:]]*LLAMA_FTYPE_[A-Z0-9_]+,[[:space:]]*"[[:space:]]*([^"]*)"' ]] || continue
        reply+=("$match[1]:${${match[2]%%[[:space:]]#}//:/\\:}")
    done
}

# reply = the tensor names of LLM_TENSOR_NAMES in src/llama-arch.cpp, without blk.%d.
_llama_cpp_tensors_read() {
    local line match mbegin mend
    local -aU names
    for line in "${(@f)$(grep -oE '\{[[:space:]]*LLM_TENSOR_[A-Z0-9_]+,[[:space:]]*"[^"]+"' $1)}"; do
        [[ $line =~ '"(blk\.%d\.)?([^"%]+)"' ]] && names+=($match[2])
    done
    reply=($names)
}

# _llama_cpp_types ggml|kv|quant|tensors [comma]: the values of the clone in $_llama_cpp_root
_llama_cpp_types() {
    local kind=$1 ggml_c=$_llama_cpp_root/ggml/src/ggml.c key
    local -a reply
    case $kind in
        ggml)
            custom_completion_cached "llama.cpp ggml types $ggml_c" $ggml_c -- _llama_cpp_ggml_types_read $ggml_c
            reply=(${reply#*=}) ;;
        kv)
            local arg_cpp=$_llama_cpp_root/common/arg.cpp
            custom_completion_cached "llama.cpp kv types $arg_cpp" $ggml_c $arg_cpp -- _llama_cpp_kv_types_read $ggml_c $arg_cpp ;;
        quant)
            local quantize=$_llama_cpp_root/tools/quantize/quantize.cpp
            custom_completion_cached "llama.cpp quant types $quantize" $quantize -- _llama_cpp_quant_read $quantize ;;
        tensors)
            local arch=$_llama_cpp_root/src/llama-arch.cpp
            custom_completion_cached "llama.cpp tensors $arch" $arch -- _llama_cpp_tensors_read $arch ;;
    esac
    (( $#reply )) || { _message -e values "$kind type"; return }
    if [[ $2 == comma ]]; then
        _runner_comma_list $kind "$kind type" $reply
    elif [[ $kind == quant ]]; then
        _describe -t types 'quantization type' reply
    else
        _wanted $kind expl "$kind ${${kind:#tensors}:+type}" compadd -a reply
    fi
}

# a comma separated list of fixed values: _llama_cpp_list <description> <value>...
_llama_cpp_list() {
    local descr=$1
    shift
    _runner_comma_list values $descr "$@"
}

# numbers: one, a list a,b or a range first-last[+step / *mult]
_llama_cpp_numbers() {
    _message -e numbers "${1:-n}: n, a list a,b or a range first-last+step / first-last*mult"
}

# .gguf files, also as the next item of a comma list
_llama_cpp_gguf() {
    [[ $1 == comma ]] && compset -P '*,'
    _files -g '*.gguf(-.)'
}

# --tensor-type <tensor name>=<ggml type>
_llama_cpp_tensor_type() {
    if compset -P '*='; then
        _llama_cpp_types ggml
    else
        local -a reply
        custom_completion_cached "llama.cpp tensors $_llama_cpp_root/src/llama-arch.cpp" \
            $_llama_cpp_root/src/llama-arch.cpp -- _llama_cpp_tensors_read $_llama_cpp_root/src/llama-arch.cpp
        _wanted tensors expl 'tensor name (a regex)' compadd -S = -q -a reply
    fi
}

# llama-quantize's positionals: <input> [<output>] <type> [<threads>]
_llama_cpp_quant_second() {
    _alternative 'types:quantization type: _llama_cpp_types quant' 'files:output model:_llama_cpp_gguf'
}
_llama_cpp_quant_third() {
    local -a reply
    custom_completion_cached "llama.cpp quant types $_llama_cpp_root/tools/quantize/quantize.cpp" \
        $_llama_cpp_root/tools/quantize/quantize.cpp -- _llama_cpp_quant_read $_llama_cpp_root/tools/quantize/quantize.cpp
    reply=(${reply%%:*})
    # <input> <type> [<threads>]: the second word is a type (a name in any case, or its number)
    if [[ ${line[2]} == <-> || -n ${(M)reply:#(#i)${line[2]}} ]]; then
        _message -e threads 'threads'
    else
        _llama_cpp_types quant
    fi
}

_llama_bench() {
    _arguments -S \
        '(- *)'{-h,--help}'[show the help]' \
        '(- *)--version[show version and build info]' \
        '--numa[numa mode]:numa mode:(distribute isolate numactl)' \
        '(-r --repetitions)'{-r,--repetitions}'[times to repeat each test]: : _message -e numbers n' \
        '--prio[process / thread priority]:priority:((-1\:low 0\:normal 1\:medium 2\:high 3\:realtime))' \
        '--delay[seconds between the tests]: : _message -e numbers seconds' \
        '(-o --output)'{-o,--output}'[output format printed to stdout]:format:(csv json jsonl md sql none)' \
        '(-oe --output-err)'{-oe,--output-err}'[output format printed to stderr]:format:(none csv json jsonl md sql)' \
        '(- *)--list-devices[list the available devices and exit]' \
        '(-v --verbose)'{-v,--verbose}'[verbose output]' \
        '--progress[print test progress indicators]' \
        '--no-warmup[skip the warmup runs]' \
        '(-fitt --fit-target)'{-fitt,--fit-target}'[fit the model to device memory with this margin per device]: : _message -e numbers MiB' \
        '(-fitc --fit-ctx)'{-fitc,--fit-ctx}'[minimum ctx size for --fit-target]: : _message -e numbers n' \
        '*'{-rpc,--rpc}'[register RPC devices (a build with GGML_RPC)]: : _message -e servers "host and port, comma separated"' \
        '*'{-m,--model}'[model files]: : _llama_cpp_gguf comma' \
        '*'{-hf,-hfr,--hf-repo}'[Hugging Face repository user/model\[\:quant\]]: : _message -e repos "user/model[:quant], comma separated"' \
        '*'{-hff,--hf-file}'[Hugging Face model file, overrides the quant of --hf-repo]: : _message -e files file' \
        '(-hft --hf-token)'{-hft,--hf-token}'[Hugging Face access token (default HF_TOKEN)]: : _message -e tokens token' \
        '--offline[use the cache only, no network]' \
        '*'{-p,--n-prompt}'[prompt tokens]: : _llama_cpp_numbers' \
        '*'{-n,--n-gen}'[generated tokens]: : _llama_cpp_numbers' \
        '*-pg[prompt and generated tokens]: : _message -e numbers pp,tg' \
        '*'{-d,--n-depth}'[context depth]: : _llama_cpp_numbers' \
        '*'{-b,--batch-size}'[batch size]: : _llama_cpp_numbers' \
        '*'{-ub,--ubatch-size}'[physical batch size]: : _llama_cpp_numbers' \
        '*'{-ctk,--cache-type-k}'[cache type for K]: : _llama_cpp_types kv comma' \
        '*'{-ctv,--cache-type-v}'[cache type for V]: : _llama_cpp_types kv comma' \
        '*'{-t,--threads}'[threads]: : _llama_cpp_numbers' \
        '*'{-C,--cpu-mask}'[CPU affinity masks]: : _message -e masks "hex,hex"' \
        '*--cpu-strict[strict CPU placement]: : _llama_cpp_list 0/1 0 1' \
        '*--poll[polling level]: : _llama_cpp_numbers 0...100' \
        '*'{-ngl,--n-gpu-layers}'[layers on the GPU]: : _llama_cpp_numbers' \
        '*'{-ncmoe,--n-cpu-moe}'[MoE layers kept on the CPU]: : _llama_cpp_numbers' \
        '*'{-sm,--split-mode}'[how to split the model across GPUs]: : _llama_cpp_list "split mode" none layer row tensor' \
        '*'{-mg,--main-gpu}'[the main GPU]: : _llama_cpp_numbers' \
        '*'{-nkvo,--no-kv-offload}'[keep the KV cache off the GPU]: : _llama_cpp_list 0/1 0 1' \
        '*'{-fa,--flash-attn}'[flash attention]: : _llama_cpp_list "flash attention" on off auto' \
        '*'{-dev,--device}'[devices]: : _message -e devices "dev0/dev1/..., comma separated combinations (--list-devices)"' \
        '*'{-lm,--load-mode}'[how the model is loaded]: : _llama_cpp_list "load mode" auto none mmap mlock mmap+mlock dio' \
        '*'{-lzm,--lazy-mode}'[lazy mode]: : _llama_cpp_list "lazy mode" on auto off' \
        '*'{-embd,--embeddings}'[embeddings]: : _llama_cpp_list 0/1 0 1' \
        '*'{-ts,--tensor-split}'[tensor split]: : _message -e splits "ts0/ts1/..., comma separated"' \
        '*'{-ot,--override-tensor}'[tensor buffer overrides]: : _message -e overrides "<tensor name pattern>=<buffer type>;..."' \
        '*'{-nopo,--no-op-offload}'[no op offload]: : _llama_cpp_list 0/1 0 1' \
        '*--no-host[no host buffer]: : _llama_cpp_list 0/1 0 1' \
        '*--repack[weight repacking]: : _llama_cpp_list 0/1 0 1'
}

_llama_quantize() {
    _arguments -S -A '-*' \
        '(- *)--help[show the usage and the types]' \
        '--allow-requantize[allow requantizing tensors that are quantized already]' \
        '--leave-output-tensor[leave output.weight un(re)quantized]' \
        '--pure[no k-quant mixtures, every tensor to the same type]' \
        '--imatrix[importance matrix file]:imatrix file:_files' \
        '(--exclude-weights)*--include-weights[use the importance matrix for this tensor]: : _llama_cpp_types tensors' \
        '(--include-weights)*--exclude-weights[do not use the importance matrix for this tensor]: : _llama_cpp_types tensors' \
        '--output-tensor-type[ggml type of output.weight]: : _llama_cpp_types ggml' \
        '--token-embedding-type[ggml type of the token embeddings]: : _llama_cpp_types ggml' \
        '*--tensor-type[quantize this tensor to this ggml type (name=type)]: : _llama_cpp_tensor_type' \
        '--tensor-type-file[a file of name=type, separated by spaces or newlines]:tensor type file:_files' \
        '--prune-layers[layer numbers to prune]: : _message -e layers "L0,L1,L2..."' \
        '--keep-split[the same shards as the input]' \
        '*--override-kv[override metadata in the quantized model]: : _message -e overrides "KEY=TYPE:VALUE (int, float, bool, str)"' \
        '--dry-run[show the final size without quantizing]' \
        '--max-buffer-size[tensor rows kept in memory per tensor (MiB, default 8192)]:MiB:(8192 4096 2048 1024)' \
        '(--target-size)--target-bpw[bits per weight to aim for, 0 - 16 (0: smallest)]: : _message -e numbers bpw' \
        '(--target-bpw)--target-size[file size to aim for (0: smallest)]: : _message -e sizes "size with b, k/kib, m/mib, g/gib or t/tib"' \
        '*--target-exclude[ggml types the automatic selection must not use]: : _llama_cpp_types ggml comma' \
        '--target-scoring[how the automatic selection scores a tensor (with --target-bpw / --target-size)]:scoring:((auto\:"measured if the imatrix has the dKLs, else estimated" estimated\:"from the weights and the imatrix" measured\:"from the dKLs of llama-imatrix --dkl-probe"))' \
        '--state-file[file to use / save (none: the default name)]:state file:_files' \
        '1:input model:_llama_cpp_gguf' \
        '2:output model or type: _llama_cpp_quant_second' \
        '3:type or threads: _llama_cpp_quant_third' \
        '4:threads: _message -e threads threads'
}

_llama_gguf_split() {
    _arguments -S -A '-*' \
        '(- *)--help[show the help]' \
        '(- *)--version[show version and build info]' \
        '(--merge)--split[split GGUF into several (the default)]' \
        '(--split --split-max-tensors --split-max-size --no-tensor-first-split)--merge[merge the splits into one GGUF]' \
        '(--merge --split-max-size)--split-max-tensors[max tensors in each split (default 128)]: : _message -e numbers n' \
        '(--merge --split-max-tensors)--split-max-size[max size of each split]:size:(500M 1G 2G 4G 8G)' \
        '(--merge)--no-tensor-first-split[no tensors in the first split]' \
        '--dry-run[print the split plan only]' \
        '--delete-splits[delete the splits while merging (unsafe)]' \
        '1:input (the first split when merging):_llama_cpp_gguf' \
        '2:output:_llama_cpp_gguf'
}

_llama_gguf_hash() {
    _arguments -S -A '-*' \
        '(- *)--help[show the help]' \
        '--xxh64[use xxh64]' \
        '--sha1[use sha1]' \
        '--sha256[use sha256]' \
        '--all[use every hash]' \
        '--no-layer[no hash per layer]' \
        '--uuid[generate a UUIDv5 id]' \
        '--check[verify against a manifest]:manifest:_files' \
        '1:GGUF file:_llama_cpp_gguf'
}

_llama_gguf() {
    _arguments \
        '1:GGUF file:_llama_cpp_gguf' \
        '2:mode:((r\:read\ the\ file w\:write\ a\ sample\ file))' \
        '3:no check:((n\:no\ check\ of\ the\ tensor\ data))'
}

_llama_simple() {
    _arguments \
        '-m[model]:model:_llama_cpp_gguf' \
        '-n[tokens to predict (default 32)]: : _message -e numbers n' \
        '-ngl[layers on the GPU (default 99)]: : _message -e numbers n' \
        '*: : _message -e prompt "prompt (default: Hello my name is)"'
}

_llama_simple_chat() {
    _arguments \
        '-m[model]:model:_llama_cpp_gguf' \
        '-c[context size (default 2048)]: : _message -e numbers n' \
        '-ngl[layers on the GPU (default 99)]: : _message -e numbers n'
}

_llama_lookup_merge() {
    _arguments \
        '(- *)'{-h,--help}'[show the help]' \
        '*:lookup cache (the last one is the merged output):_files -g "*.bin(-.)"'
}

_llama_convert_llama2c() {
    _arguments \
        '(- *)'{-h,--help}'[show the help]' \
        '--copy-vocab-from-model[gguf llama model or llama2.c vocabulary to copy the vocab from]:vocab:_files -g "*.(gguf|bin)(-.)"' \
        '--llama2c-model[llama2.c model to convert (required)]:llama2.c model:_files -g "*.bin(-.)"' \
        '--llama2c-output-model[the converted model]:output:_llama_cpp_gguf'
}

_ggml_rpc_server() {
    _arguments \
        '(- *)'{-h,--help}'[show the help]' \
        '(-t --threads)'{-t,--threads}'[threads for the CPU device]: : _message -e numbers n' \
        '(-d --device)'{-d,--device}'[devices, comma separated]: : _message -e devices "dev1,dev2,..."' \
        '(-H --host)'{-H,--host}'[host to bind to (default 127.0.0.1)]:host:(127.0.0.1 0.0.0.0 localhost)' \
        '(-p --port)'{-p,--port}'[port to bind to (default 50052)]:port:(50052)' \
        '(-c --cache)'{-c,--cache}'[local file cache]'
}

typeset -gA _llama_cpp_tools=(
    llama-bench _llama_bench
    llama-quantize _llama_quantize
    llama-gguf-split _llama_gguf_split
    llama-gguf-hash _llama_gguf_hash
    llama-gguf _llama_gguf
    llama-simple _llama_simple
    llama-simple-chat _llama_simple_chat
    llama-lookup-merge _llama_lookup_merge
    llama-convert-llama2c-to-ggml _llama_convert_llama2c
    ggml-rpc-server _ggml_rpc_server
)

_llama_cpp_tool_launch() {
    local _llama_cpp_root REPLY
    custom_completion_root code/ml/llama.cpp ${=_llama_cpp_markers} || return 1
    _llama_cpp_root=$REPLY
    ${_llama_cpp_tools[${words[1]:t}]}
    return 0
}
custom_completion_launcher _llama_cpp_tool_launch ${(k)_llama_cpp_tools}
