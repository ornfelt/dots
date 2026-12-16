# GptGenerate and its ports ({code_root_dir}/dev/wow/my_wow_docs: GptGenerate in C#, GptGen/{cpp,go,
# java,py,rust,ts}): the generator, its tests and the skeleton tool, with the same args in every
# language. The generator reads args only in a build with its appconfig switch.
#
#   dotnet run --project GptGenerate.Tests -- --test=<Tab>    also -p of cargo run, npm test --
#   go run -tags tests . --<Tab>                              -tags skeletontest, -tags appconfig
#   python run_skeleton.py --<Tab>                            also node / ts-node / java
#   ./build_run_tests.sh silent --test=<Tab>

typeset -g _gptgen_dir=dev/wow/my_wow_docs

# -name value, -name=value, with one dash or two
_gptgen_app() {
    _arguments \
        '(-mode --mode)'{-mode=,--mode=}'[what to do]:mode:((skeleton\:"skeletons of the files" describe\:"describe the files (the default)" implement\:"implement the skeletons"))' \
        '(-backend --backend)'{-backend=,--backend=}'[where the provider config is]:backend:((none\:"nowhere (the default)" mysql\:"MySQL" sqlite\:"SQLite" postgres\:"PostgreSQL" redis\:"Redis"))' \
        '(-override --override)'{-override=,--override=}'[always this provider]:provider:(none openai claude google llamacpp ollama)' \
        '(-mock --mock)'{-mock,--mock}'[canned answers, no provider]' \
        '(-config --config)'{-config=,--config=}'[the file with the database login]:config:_files' \
        '(-db --db)'{-db=,--db=}'[the database name]:database:' \
        '(- *)'{-h,--help}'[print the help]'
}

# Each value is the next word
_gptgen_skeleton() {
    _arguments \
        '--input[the dir to read]:input dir:_files -/' \
        '--output[the dir to write the skeletons to]:output dir:_files -/' \
        '--ref-dir[compare with the skeletons in this dir]:reference dir:_files -/' \
        '--keep-comments[leave the comments in]' \
        '(--metadata-inline --no-metadata)--metadata[the metadata in a file of its own]' \
        '(--metadata --no-metadata)--metadata-inline[the metadata in the skeleton]' \
        '(--metadata --metadata-inline)--no-metadata[no metadata]' \
        '(--no-skip-short)--skip-short[leave short methods as they are]' \
        '(--skip-short)--no-skip-short[short methods become skeletons too]' \
        '(--no-collapse-blanks)--collapse-blanks[one blank line in place of several]' \
        '(--collapse-blanks)--no-collapse-blanks[keep the blank lines]' "$@"
}

# reply = the names that the tests are registered with, and what several of them start with
_gptgen_test_names_read() {
    local name
    local -a names=(${(f)"$(grep -hoP '\.Register\("\K[^"]+' $@ 2>/dev/null)"})
    reply=()
    for name in ${(ou)names}; do
        [[ $name == *.*.* ]] && reply+=(${name%.*})
        reply+=(${name%%.*} $name)
    done
    reply=(${(ou)reply})
}

# every language has the tests of the python port
_gptgen_test_names() {
    local REPLY
    local -a reply files
    custom_completion_root $_gptgen_dir GptGen/py/run_tests.py || return 1
    files=($REPLY/GptGen/py/*_tests.py(N))
    (( $#files )) || return 1
    custom_completion_cached "gptgen tests" $files -- _gptgen_test_names_read $files
    _runner_comma_list tests 'test, or the start of several' $reply
}

_gptgen_reset_targets() {
    local -a targets=('all:every one of them' 'sqlite:SQLite' 'mysql:MySQL')
    [[ $words[1] == */(GptGenerate|java)/* ]] && targets+=('postgres:PostgreSQL' 'redis:Redis')
    _describe -V -t targets 'database' targets
}

_gptgen_tests() {
    _arguments \
        '--list[print the names of the tests]' \
        '--test=-[run only these tests, comma separated]:tests:_gptgen_test_names' \
        '--reset-only=-[drop the test database and stop]:database:_gptgen_reset_targets' \
        '--advanced[the big models in the provider tests]' \
        '(- *)'{-h,--help}'[print the help]' "$@"
}

_gptgen_java_build() { _arguments '1:output:((silent\:"do not print the commands"))' }
_gptgen_java_tests() { _gptgen_tests '1:output:((silent\:"do not print the commands"))' }

# the C++ placeholder options
_gptgen_cpp_skeleton() {
    _gptgen_skeleton \
        '(--no-placeholder)--placeholder[the text in place of a body]:text:' \
        '(--placeholder)--no-placeholder[the default text of the language]'
}

custom_completion_register _gptgen_app GptGen
custom_completion_register _gptgen_tests GptGenTests
custom_completion_register _gptgen_cpp_skeleton SkeletonProcessorMain
custom_completion_script _gptgen_app GptGen/py/main.py GptGen/ts/src/Main.ts GptGen/ts/dist/Main.js \
    GptGen/java/src/gptgenerate.Main
custom_completion_script _gptgen_tests GptGen/py/run_tests.py GptGen/ts/src/tests/TestProgram.ts \
    GptGen/ts/dist/tests/TestProgram.js GptGen/java/src/gptgenerate.tests.TestMain
custom_completion_script _gptgen_skeleton GptGen/py/run_skeleton.py GptGen/ts/src/TestSkeleton.ts \
    GptGen/ts/dist/TestSkeleton.js GptGen/java/src/gptgenerate.SkeletonTestMain
custom_completion_script _gptgen_java_build GptGen/java/src/build.sh
custom_completion_script _gptgen_java_tests GptGen/java/src/build_run_tests.sh

# the build tag picks the program
_gptgen_go_app() {
    case $_gptgen_line in
        *\ -tags[=\ ]*skeletontest*) _gptgen_skeleton ;;
        *\ -tags[=\ ]*tests*) _gptgen_tests ;;
        *\ -tags[=\ ]*appconfig*) _gptgen_app ;;
        *) _message 'no args without -tags appconfig, tests or skeletontest' ;;
    esac
}

_gptgen_npm_app() {
    case $_runner_npm_script in
        test*) _gptgen_tests ;;
        skeleton*) _gptgen_skeleton ;;
        start|dev) _gptgen_app ;;
        *) _message 'no args' ;;
    esac
}

_gptgen_launch() {
    local REPLY _gptgen_line="$words[*]"
    case ${words[1]:t} in
        go)
            custom_completion_root -m $_gptgen_dir/GptGen/go go.mod main_skeletontest.go || return 1
            _runner_go $REPLY _gptgen_go_app ;;
        cargo)
            custom_completion_root -m $_gptgen_dir/GptGen/rust/gpt_gen \
                gpt_generate_tests/Cargo.toml skeleton_test/Cargo.toml || return 1
            _runner_cargo_workspace $REPLY gpt_gen gpt_gen=_gptgen_app \
                gpt_generate_tests=_gptgen_tests skeleton_test=_gptgen_skeleton ;;
        npm)
            custom_completion_root -m $_gptgen_dir/GptGen/ts package.json src/TestSkeleton.ts || return 1
            _runner_npm $REPLY _gptgen_npm_app ;;
        dotnet)
            custom_completion_root -m $_gptgen_dir/GptGenerate GptGenerate.sln GptGenerate.Shared || return 1
            _runner_dotnet_solution $REPLY GptGenerate.sln Directory.Build.props GptGenerate=_gptgen_app \
                GptGenerate.Tests=_gptgen_tests GptGenerate.SkeletonTests=_gptgen_skeleton ;;
    esac
}
custom_completion_launcher _gptgen_launch go cargo npm dotnet

# --- the tree-sitter parser ----------------------------------------------------------------------

_gptgen_parser_test() {
    local -a own=()
    [[ ${words[1]:t} == parser_test_new.py ]] && own=(
        '--ignore[files and dirs/ to leave out, comma separated]:rules:'
        '(- *)'{-h,--help}'[print the usage]'
    )
    _arguments \
        '1:file or dir to parse:_files' \
        '(--file)--dir[the path is a dir (default\: look)]' \
        '(--dir)--file[the path is a file]' \
        '--use-input-dir[write next to the input, not to the cwd]' \
        '--no-recursive[only the files in the dir itself]' $own
}
custom_completion_script _gptgen_parser_test my_wow_docs/scripts/parser_test{,_linux,_new}.py
