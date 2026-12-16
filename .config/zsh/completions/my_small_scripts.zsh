# The scripts with args in the repos of small samples, $code_root_dir/dev/{py/my_py,cpp/my_cplusplus,
# js/my_js,java/my_java,cs/WowBot}.
# An argparse script needs no entry here unless a value needs more than its parser says: _repos.zsh
# completes the others.
#
#   my_py/scripts       gpt.py, gpt_model_based.py, claude.py, gemini.py, mistral.py, read_file.py,
#                       parse.py (its operations), parse_unique.py
#                       raspberry/Server: main.py, test.py
#   my_cplusplus        wh_parser
#   my_js               js-benchmarks/run.py, keybinds/ParseSourceKeybinds (C# and python)
#   my_java             the build.sh of testing/dll_testing and testing/sql_testing
#   WowBot              keep_awake.py, keep_awake_alt.py, java Main

# <file> [<start line> [<end line>]], or stdin
_my_small_file_lines() {
    _arguments '1:file:_files' '2:start line:' '3:end line (default the last)::'
}

# reply = the operations that parse.py tests
_my_small_operations_read() {
    local line
    local -a match mbegin mend
    reply=()
    for line in ${(f)"$(<$1)"}; do
        [[ $line =~ "operation == '([a-z0-9]+)'" ]] && reply+=($match[1])
    done
}

_my_small_operations() {
    local -a reply
    custom_completion_cached "my_py operations $words[1]" $words[1] -- _my_small_operations_read $words[1]
    _wanted operations expl 'operation' compadd -a reply
}

_my_small_parse() {
    _arguments '1:operation:_my_small_operations' '2:file (default stdin):_files' '3:start line:' '4:end line:'
}

_my_small_parse_unique() {
    _arguments '1:file:_files' '2:sort the lines:((0\:"keep the order (the default)" 1\:sort))'
}

custom_completion_script _my_small_file_lines my_py/scripts/{gpt,gpt_model_based,read_file}.py \
    my_py/scripts/{claude/claude,gemini/gemini,mistral/mistral}.py
custom_completion_script _my_small_parse my_py/scripts/parse.py
custom_completion_script _my_small_parse_unique my_py/scripts/parse_unique.py

_my_small_raspberry_main() { _arguments '-t[start the tcp server at once]' '-n[without the window]' }
_my_small_raspberry_test() { _arguments '1:part:(Led Motor Ultrasonic Infrared Servo ADC Buzzer)' }
custom_completion_script _my_small_raspberry_main raspberry/Server/main.py
custom_completion_script _my_small_raspberry_test raspberry/Server/test.py

# --- my_cplusplus --------------------------------------------------------------------------------

# without args it asks for them; quests are the only type it takes on the command line
_my_small_wh_parser() {
    _arguments \
        '1:locale:((1\:English 2\:Korean 3\:French 4\:German 5\:Chinese 6\:Spanish 7\:Russian))' \
        '2:expansion:((1\:Classic 2\:TBC 3\:WotLK))' \
        '3:type:((1\:quest))' \
        '4:quest id:' \
        '5:part:((1\:title 2\:description 3\:objectives 4\:progress 5\:completion 6\:"main objective" 7\:"list objectives"))'
}
custom_completion_register _my_small_wh_parser wh_parser

# --- my_js ---------------------------------------------------------------------------------------

_my_small_suites() { _cs_comma_values all SunSpider Kraken Octane }

_my_small_js_benchmarks() {
    _py_argparse --suites=_my_small_suites '--executable=_command_names -e' --output=_files
}
custom_completion_script _my_small_js_benchmarks js-benchmarks/run.py

# the names of the projects whose keybinds it parses (the python port has the same)
_my_small_keybind_projects() {
    local REPLY
    custom_completion_root dev/js/my_js/keybinds/ParseSourceKeybinds ParseSourceKeybinds.csproj || return 1
    _arguments "1:project (default all): _cs_strings Name project $REPLY/ProjectConfigurations.cs"
}

_my_small_launch() {
    _gfx_projects_launch 'dotnet|ParseSourceKeybinds.csproj|/ParseSourceKeybinds|_my_small_keybind_projects'
}
custom_completion_launcher _my_small_launch dotnet
custom_completion_register _my_small_keybind_projects ParseSourceKeybinds
custom_completion_script _my_small_keybind_projects ParseSourceKeybinds_py/main.py

# --- my_java -------------------------------------------------------------------------------------

_my_small_java_build() { _arguments '1:keyword:((silent\:"reduce logging"))' }
custom_completion_script _my_small_java_build testing/dll_testing/{alt,simple,src}/build.sh \
    testing/sql_testing/src/build.sh

# --- WowBot --------------------------------------------------------------------------------------

_my_small_wowbot() {
    _arguments \
        '1:system:((0\:Windows 1\:Linux))' \
        '2:server:((0\:other 1\:azerothcore))' \
        '3:settings of a server that is not local:'
}
custom_completion_script _my_small_wowbot WowBot/java/Main.java WowBot/java/Main
