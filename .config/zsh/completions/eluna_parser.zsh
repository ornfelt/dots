# LuaLS-Eluna-Parser ({code_root_dir}/dev/wow/azerothcore_lua_scripts/other/LuaLS-Eluna-Parser): Lua
# stubs from the Eluna API docs. runParser.sh <parser.py> <docs dir> <output dir> [debug] runs
# parser.py <html dir> <output dir> [debug] for each class dir of the docs (ElunaLuaEngine.github.io).
# Common names: only these two scripts, by their dir.
#
#   ./runParser.sh <Tab>                the parser.py beside it, then the dirs, then true / false
#   python parser.py <Tab>              the html dir, the output dir, true / false

typeset -g _eluna_parser_dir='*/LuaLS-Eluna-Parser'

_eluna_parser_debug() {
    _wanted values expl 'debug' compadd false true
}

_eluna_parser_run() {
    _arguments \
        '1:parser.py:_files -g "parser.py(-.)"' \
        '2:the docs dir (ElunaLuaEngine.github.io, its class dirs Aura ... WorldPacket):_files -/' \
        '3:output dir:_files -/' \
        '4:debug (default false):_eluna_parser_debug'
}

_eluna_parser_py() {
    _arguments \
        '1:html dir (a class dir of the docs, with index.html):_files -/' \
        '2:output dir:_files -/' \
        '3:debug:_eluna_parser_debug'
}

_eluna_parser_sh_launch() {
    local exe=${words[1]/#(\~|\$HOME)/$HOME}
    [[ $exe == */* ]] || return 1
    [[ ${exe:a:h} == ${~_eluna_parser_dir} ]] || return 1
    _eluna_parser_run
    return 0
}
custom_completion_launcher _eluna_parser_sh_launch runParser.sh

_eluna_parser_py_launch() {
    local REPLY
    local -i at
    for (( at = 2; at < CURRENT; at++ )); do
        [[ $words[at] == -* ]] || break
    done
    (( at < CURRENT )) || return 1
    _script_completion_path $words[at] 1
    [[ ${REPLY:t} == parser.py && ${REPLY:h} == ${~_eluna_parser_dir} ]] || return 1
    words=("$REPLY" "${(@)words[at+1,-1]}")
    (( CURRENT -= at - 1 ))
    _eluna_parser_py
    return 0
}
custom_completion_launcher _eluna_parser_py_launch python python3
