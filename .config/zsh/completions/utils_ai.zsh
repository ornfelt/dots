# The AI programs of {code_root_dir}/dev/x/utils/ai, each in several languages:
#
#   llama2, llama3 (cpp, cs, go, java, js, lua, py, rs, ts)   generate text / chat from a checkpoint
#       python main.py <Tab>                    the .bin checkpoints of code/ml/llama2.c or llama3.2.c
#       go run main.go model.bin -m <Tab>       generate, chat
#       cargo run --release -- model.bin -<Tab>
#   llama3_api, main_api.py, main_api.go        the same model behind an OpenAI-compatible server: every
#                                               language spells --host and --port its own way
#   llama3/tests/test_api.py                    python test_api.py --tests <Tab>
#   block_world (c++, cs, go, java, lua, python, rust, ts), the optimized versions too
#       lua main.lua --games <Tab>              npm run dev -- --threads <Tab>
#   TorchLess, llama3_train_cs                  dotnet run -- train --<Tab> (the keys of RunTrain)
#   llama3_train_cs/read_story.py, copy_tokenizer.sh, ai_usage_dashboard/app.py
#   llama_cpp_testing, ollama_testing           python ..._tests.py --run <Tab> (the tests in the file)
#
# The block_world_bfs, maze and chance programs take no args.

# _utils_ai_checkpoints <clone>...: the checkpoints of the clones in {code_root_dir}/code/ml (the
# exported ones are in out/), then any other .bin
_utils_ai_checkpoints() {
    local clone
    local -a models=()
    for clone in "$@"; do
        models+=(${code_root_dir%/}/code/ml/$clone/{,out/}*.bin(N))
    done
    models=(${models:#*/tokenizer.bin})
    _alternative 'models:model:compadd -a models' 'files:checkpoint:_files -g "*.bin"'
}

typeset -g _utils_ai_tokenizer='tokenizer:_files -g "*.bin"'

# the args of the llama2 and llama3 ports: the checkpoint, then pairs of a one letter option and a value
_utils_llama_run() {
    _arguments \
        "1:checkpoint: _utils_ai_checkpoints $1" \
        '-t[the temperature, 0 = always the likeliest token (default 1.0)]:temperature:(0 0.7 0.8 1.0)' \
        '-p[top-p sampling, 1.0 = off (default 0.9)]:p:(0.9 0.95 1.0)' \
        '-s[the random seed (default the time)]:seed:(42)' \
        "-n[the steps to run, 0 = the model's max (default 256)]:steps:(0 64 128 256 512)" \
        '-i[the input prompt]:prompt:("Once upon a time")' \
        "-z[the tokenizer (default tokenizer.bin here, else beside the checkpoint's dir)]:$_utils_ai_tokenizer" \
        '-m[the mode]:mode:((generate\:"continue the prompt (the default)" chat\:"answer in turns"))' \
        '-y[the system prompt of the chat mode]:system prompt:'
}

typeset -g _utils_ai_hosts='host:((127.0.0.1\:"this PC only" 0.0.0.0\:"every interface"))'
typeset -g _utils_ai_ports='port:((8080\:"the default"))'

# the servers: the language is in the path
_utils_llama3_api() {
    local tokenizer="-z[the tokenizer (default tokenizer.bin)]:$_utils_ai_tokenizer"
    local host="[the address to bind]:$_utils_ai_hosts" port="[the port]:$_utils_ai_ports"
    local -a specs=("1:checkpoint: _utils_ai_checkpoints llama3.2.c")
    case $1 in
        */py/*)
            _py_argparse '--checkpoint=_utils_ai_checkpoints llama3.2.c' \
                '--tokenizer=_files -g "*.bin"' '--host=(127.0.0.1 0.0.0.0)'
            return ;;
        */go/*)
            specs+=("$tokenizer" "-host$host" "-port$port") ;;
        */java/*)
            specs+=(
                "$tokenizer" "-host$host" "-port$port"
                '-s[the random seed (default the time)]:seed:(42)'
                '-t[the default temperature (0.8)]:temperature:(0 0.7 0.8 1.0)'
                '-p[the default top-p (0.9)]:p:(0.9 0.95 1.0)'
            ) ;;
        */rust/*)
            specs+=("$tokenizer" "-H$host" "-P$port") ;;
        */ts/*)
            specs+=("(--tokenizer)$tokenizer" "(-z)--tokenizer${tokenizer#-z}" "--host$host" "--port$port") ;;
        */cs/*)
            specs+=("$tokenizer" "(-H --host)"{-H,--host}"$host" "(-P --port)"{-P,--port}"$port") ;;
        *)
            specs+=("$tokenizer" "--host$host" "--port$port") ;;
    esac
    _arguments $specs
}

# every llama program: llama3_api builds a llama3 too, so the path decides
_utils_llama() {
    local REPLY
    _script_completion_path $words[1]
    case $REPLY in
        */llama3_api/*|*/main_api.*|*/llama3_api(|.exe)) _utils_llama3_api $REPLY ;;
        */llama3/*|*/llama3(|.exe)) _utils_llama_run llama3.2.c ;;
        *) _utils_llama_run llama2.c ;;
    esac
}

_utils_block_world() {
    _arguments \
        '(-n --games)'{-n,--games}'[the games to solve, _ is allowed (default 1_000_000)]:games:(10 100_000 1_000_000 10_000_000)' \
        '(-t --threads)'{-t,--threads}'[the worker threads (default 0, one per cpu)]:threads:(0 1 4 8)' \
        '(-v --verbose)'{-v,--verbose}'[print the boards (very slow with many games)]' \
        '(- *)'{-h,--help}'[print the help]'
}

_utils_torchless() {
    _arguments '1:model file:_files' '2:prompt:("Once upon a time")'
}

# --- llama3_train_cs -----------------------------------------------------------------------------

# reply = the keys RunTrain reads (Program.cs): key|type|the default of TrainConfig (Trainer.cs)
_utils_llama_train_read() {
    local line match mbegin mend
    local -A defaults=()
    reply=()
    for line in "${(@f)$(<$2)}"; do
        [[ $line =~ '^ *public [a-z]+\?? ([A-Za-z0-9]+) \{ get; set; \} = "?([^;"]+)"?;' ]] &&
            defaults[$match[1]]=$match[2]
    done
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ 'TryGetValue\("([a-z0-9_]+)", out (var )?v\)\) cfg\.([A-Za-z0-9]+) = ([a-z]*)' ]] || continue
        reply+=("$match[1]|$match[4]|${defaults[$match[3]]}")
    done
}

# one spec per key: they are only read as --key=value
_utils_llama_train_specs() {
    local root=$1 entry action
    local -a fields
    reply=()
    [[ -r $root/Program.cs && -r $root/Trainer.cs ]] || return 1
    custom_completion_cached "llama train keys $root" $root/Program.cs $root/Trainer.cs -- \
        _utils_llama_train_read $root/Program.cs $root/Trainer.cs
    local -a entries=($reply)
    reply=()
    for entry in $entries; do
        fields=("${(@s:|:)entry}")
        case $fields[1] in
            vocab_source) action='(llama2 llama3)' ;;
            init_from) action='(scratch resume)' ;;
            device) action='(cpu cuda)' ;;
            out_dir) action='_files -/' ;;
            *)
                action="(${fields[3]%%(null|f)})"
                [[ $fields[2] == bool ]] && action='(true false)' ;;
        esac
        reply+=("--$fields[1]=-[${fields[2]:-text}, default ${${fields[3]:#null}:-set by vocab_source}]:$fields[1]:$action")
    done
}

_utils_llama_train() {
    local root=${words[1]:a:h} REPLY
    local -a reply specs
    [[ -r $root/Trainer.cs ]] || { custom_completion_root dev/x/utils/ai/llama3_train_cs LlamaSharp.csproj && root=$REPLY }
    if (( CURRENT == 2 )); then
        local -a commands=(
            'download:download the TinyStories dataset'
            'pretokenize:tokenize it with the Llama 2 or 3 tokenizer'
            'train:train the model'
        )
        _describe -V -t commands 'command' commands
        return
    fi
    case $words[2] in
        pretokenize)
            specs=(
                '--vocab_source=-[the tokenizer (default llama3)]:tokenizer:(llama2 llama3)'
                '--max_shards=-[only the first shards (default 0, all)]:shards:(0 1 3)'
            ) ;;
        train)
            _utils_llama_train_specs $root && specs=($reply) ;;
    esac
    (( $#specs )) || { _message 'no more arguments'; return }
    shift words
    (( CURRENT-- ))
    _arguments $specs
}

_utils_read_story() {
    _py_argparse 'mode=(random random_from specific list)' '--count=(5 10 all)'
}

_utils_copy_tokenizer() {
    _arguments '1:model dir (with tokenizer.json and tokenizer.model):_files -/'
}

# --- the scripts that talk to a server -----------------------------------------------------------

# the tests of the script: the name= of its TestCase entries
_utils_ai_tests_read() {
    reply=(${(M)${(f)"$(<$1)"}:#[[:space:]]#name=\"*})
    reply=(${(u)${reply#*\"}%%\"*})
}

_utils_ai_tests() {
    local -a reply
    custom_completion_cached "utils ai tests $words[1]" $words[1] -- _utils_ai_tests_read $words[1]
    _wanted -V tests expl 'test' compadd -- $reply
}

_utils_llama_cpp_tests() {
    _py_argparse '--run=_utils_ai_tests' '--url=(http\://localhost\:8080)' '--out-dir=_files -/'
}

_utils_ollama_tests() {
    _py_argparse '--run=_utils_ai_tests' '--base-url=(http\://localhost\:11434)'
}

_utils_llama3_test_api() {
    _py_argparse '--url=(http\://127.0.0.1\:8080)'
}

_utils_ai_launch() {
    _gfx_projects_launch \
        'cargo|Cargo.toml|/ai/llama2/rs|_utils_llama' \
        'cargo|Cargo.toml|/ai/llama3/rust/llama3|_utils_llama' \
        'cargo|Cargo.toml|/ai/llama3/rust/llama3_api|_utils_llama' \
        'cargo|Cargo.toml|/ai/block_world/rust/block_world|_utils_block_world' \
        'cargo|Cargo.toml|/ai/block_world/rust/block_world_optimized|_utils_block_world' \
        'npm|package.json|/ai/llama2/ts|_utils_llama' \
        'npm|package.json|/ai/llama3/ts/llama3|_utils_llama' \
        'npm|package.json|/ai/llama3/ts/llama3_api|_utils_llama' \
        'npm|package.json|/ai/block_world/ts/block_world|_utils_block_world' \
        'npm|package.json|/ai/block_world/ts/block_world_optimized|_utils_block_world' \
        'dotnet|llama2.csproj|/ai/llama2/cs/llama2|_utils_llama' \
        'dotnet|llama3.csproj|/ai/llama3/cs/llama3|_utils_llama' \
        'dotnet|llama3.csproj|/ai/llama3/cs/llama3_api|_utils_llama' \
        'dotnet|BlockWorld.csproj|/BlockWorld|_utils_block_world' \
        'dotnet|BlockWorldOptimized.csproj|/BlockWorldOptimized|_utils_block_world' \
        'dotnet|TorchLess.csproj|/ai/TorchLess|_utils_torchless' \
        'dotnet|LlamaSharp.csproj|/ai/llama3_train_cs|_utils_llama_train'
}

custom_completion_launcher _utils_ai_launch cargo npm dotnet
custom_completion_register _utils_llama llama2 llama2_rs llama3 llama3_api
custom_completion_register _utils_block_world block_world block_world_optimized BlockWorld BlockWorldOptimized
custom_completion_register _utils_torchless TorchLess
custom_completion_register _utils_llama_train LlamaSharp
custom_completion_script _utils_llama \
    llama2/go/main.go llama2/java/llama2.java llama2/java/Llama2 llama2/js/llama2.js llama2/lua/llama2.lua \
    llama2/py/main.py llama2/ts/src/llama2.ts llama2/ts/dist/llama2.js \
    llama3/go/main.go llama3/go/main_api.go llama3/java/llama3/{Llama3.java,Llama3} \
    llama3/java/llama3_api/{Llama3.java,Llama3} llama3/py/{main,main_alt,main_api}.py \
    llama3/ts/llama3/{src/llama3.ts,dist/llama3.js} llama3/ts/llama3_api/{src/server.ts,dist/server.js}
custom_completion_script _utils_block_world \
    block_world/{go,go/optimized}/main.go block_world/{java,java/optimized}/{Main.java,Main} \
    block_world/{lua,lua/optimized}/main.lua \
    block_world/python/{block_world_processing,block_world_processing_optimized}.py \
    block_world/ts/{block_world,block_world_optimized}/{src/block_world.ts,dist/block_world.js}
custom_completion_script _utils_read_story llama3_train_cs/read_story.py
custom_completion_script _utils_copy_tokenizer llama3_train_cs/copy_tokenizer.sh
custom_completion_script _py_argparse ai/ai_usage_dashboard/app.py
custom_completion_script _utils_llama3_test_api llama3/tests/test_api.py
custom_completion_script _utils_llama_cpp_tests \
    apply_template/llama_apply_template_tests.py completion/llama_completion_tests.py \
    count_tokens/llama_count_tokens_tests.py openai_compat/llama_oai_tests.py props/llama_props_tests.py \
    tokenize/llama_tokenize_detokenize_tests.py
custom_completion_script _utils_ollama_tests \
    gen_completion/llama_completion_tests.py gen_completion_chat/llama_chat_tests.py \
    gen_embed/ollama_misc_tests.py gen_info/ollama_meta_tests.py
