# The other programs of {code_root_dir}/dev/x/utils (the AI ones are in utils_ai.zsh, the tree-sitter
# ones in utils_treesitter.zsh):
#
#   FlowDocGen              dotnet run -- --diagram <Tab>
#   beer-journal, wine-journal (py_flask)   python run.py --<Tab>, scripts/run.sh --<Tab>
#   nodes                   the node search in c, cpp, cs, go, java, lua, python, rust and ts:
#                           go run main.go nodes_formatted.txt <Tab> (the map ids)
#   nodes/python/bfs_pyvis.py, solace/py/live_plot_events.py
#   the java build.sh scripts that only take silent (nodes/java, cfg/java, math/java)

_utils_flowdocgen() {
    _arguments \
        '*'{-i,--input}'[a source dir to scan (repeatable)]:dir:_files -/' \
        '(-o --output)'{-o,--output}'[the dir of the generated site (default flowdoc-out)]:dir:_files -/' \
        '--diagram[the diagram engine]:engine:((mermaid\:"drawn in the page (the default)" plantuml\:"drawn by PlantUML (puml)"))' \
        '--plantuml-jar[plantuml.jar, for --prerender-plantuml]:jar:_files -g "*.jar"' \
        '--prerender-plantuml[draw the PlantUML diagrams as SVG now]' \
        '--plantuml-no-links[no links in the PlantUML states]' \
        '--paths[how the source paths are shown]:mode:((repo\:"relative to the git repo (the default)" input\:"relative to the -i dir" absolute\:"full paths"))' \
        '--theme[a color theme (default gruvbox)]:json: _utils_flowdocgen_themes' \
        '--log[the log file (default <output>/flowdocgen.log)]:file:_files' \
        '(-v --verbose)'{-v,--verbose}'[log more]' \
        '*--ignore-dir[a dir name to skip (repeatable)]:dir name:(node_modules bin obj)' \
        '*--ignore-glob[skip the files that match (repeatable)]:glob:("**/Generated/*.cs")' \
        '*--source-ext[an extension to scan, the first one replaces .cs and .flow]:extension:(.cs .flow)' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:source dir:_files -/'
}

# the themes of the project, then any .json
_utils_flowdocgen_themes() {
    local REPLY
    local -a themes=()
    custom_completion_root dev/x/utils/FlowDocGen FlowDocGen.csproj && themes=($REPLY/themes/*.json(N))
    _alternative 'themes:theme:compadd -a themes' 'files:theme file:_files -g "*.json"'
}

# --- the journals --------------------------------------------------------------------------------

typeset -g _utils_journal_hosts='host:((127.0.0.1\:"this PC only (the default)" 0.0.0.0\:"every interface"))'

_utils_journal_run_py() {
    _py_argparse '--host=(127.0.0.1 0.0.0.0)' '--data-file=_files -g "*.json"'
}

_utils_journal_run_sh() {
    _arguments \
        '(-i --image-dir 1)'{-i,--image-dir}'[the photos, as the positional]:dir:_files -/' \
        '(-d --data-file)'{-d,--data-file}'[the collection]:json:_files -g "*.json"' \
        "(-H --host --lan)"{-H,--host}"[the address to bind]:$_utils_journal_hosts" \
        '(-p --port)'{-p,--port}'[the port]:port:(5000 5001 8080)' \
        '(-H --host)--lan[every interface, for the phone (--host 0.0.0.0)]' \
        '--python[the python that makes the venv (default python3)]:python:_command_names -e' \
        '(--no-venv)--venv[the venv (default .venv)]:dir:_files -/' \
        '(--venv)--no-venv[the current environment as it is]' \
        '--reinstall[install the requirements again]' \
        '--dev[the Flask debug mode, with auto reload]' \
        '--debug[print the commands, run nothing]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-i --image-dir)1:photo dir:_files -/'
}

# --- nodes ---------------------------------------------------------------------------------------

# the maps the sources name
_utils_nodes_maps() {
    local -a maps=(
        '0:Eastern Kingdoms' '1:Kalimdor' '530:Outland' '571:Northrend' '30:Alterac Valley'
        '489:Warsong Gulch' '529:Arathi Basin' '566:Eye of the Storm' '559:Nagrand Arena'
        "562:Blade's Edge Arena"
    )
    _describe -V -t maps 'map id' maps
}

# the formatted node files of nodes/python, then any .txt
_utils_nodes_files() {
    local REPLY
    local -a files
    _script_completion_path $words[1]
    files=(${REPLY%%/nodes/*}/nodes/python/*nodes_formatted*.txt(N))
    files=(${files#$PWD/})
    _alternative 'nodes:node file:compadd -f -a files' 'files:node file:_files -g "*.txt"'
}

# [file] [map id]; the C# one takes the map id alone too when it reads the db (UseDb), and only bfs.py
# has an option
_utils_nodes() {
    local REPLY
    local -a specs=('1:node file (not read with USE_DB on):_utils_nodes_files' '2:map id:_utils_nodes_maps')
    _script_completion_path $words[1]
    case $REPLY in
        */nodes/cs/*)
            specs[1]='1:map id, or with UseDb off the node file:{ _utils_nodes_maps; _utils_nodes_files }' ;;
        */bfs.py)
            specs+=('--verbose[log more]') ;;
    esac
    _arguments $specs
}

# --- the small ones ------------------------------------------------------------------------------

_utils_live_plot() {
    _py_argparse '--freq=(10s 1min 5min 1h)'
}

_utils_java_build() {
    _arguments '1:keyword:((silent\:"do not print the commands"))'
}

_utils_tools_launch() {
    _gfx_projects_launch \
        'cargo|Cargo.toml|/nodes/rust/node_search|_utils_nodes' \
        'npm|package.json|/nodes/ts/node_search|_utils_nodes' \
        'dotnet|FlowDocGen.csproj|/FlowDocGen|_utils_flowdocgen' \
        'dotnet|NodeSearch.csproj|/NodeSearch|_utils_nodes'
}

custom_completion_launcher _utils_tools_launch cargo npm dotnet
custom_completion_register _utils_flowdocgen FlowDocGen
custom_completion_register _utils_nodes NodeSearch node_search
custom_completion_script _utils_journal_run_py {beer-journal,wine-journal}/py_flask/run.py
custom_completion_script _utils_journal_run_sh {beer-journal,wine-journal}/py_flask/scripts/run.sh
custom_completion_script _utils_nodes \
    utils/nodes/go/main.go utils/nodes/java/{Main.java,Main} utils/nodes/lua/main.lua \
    utils/nodes/python/bfs.py utils/nodes/ts/node_search/{index.ts,dist/index.js}
custom_completion_script _py_argparse utils/nodes/python/bfs_pyvis.py
custom_completion_script _utils_live_plot solace/py/live_plot_events.py
custom_completion_script _utils_java_build \
    utils/nodes/java/build.sh utils/cfg/java/cfg/src/build.sh utils/math/java/Combinatorics/src/build.sh
