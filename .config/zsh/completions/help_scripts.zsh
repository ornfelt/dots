# help.sh (.help) and help_old.sh (.help_old): command cheat sheets per language or tool;
# health_check.sh in {my_notes_path}/scripts; llama.sh (.llama).
#
#   help.sh <Tab>                   the topics (the aliases in scripts/help_data.json)
#   help.sh git <Tab>               its sections, as the keyword

# "alias": "mode" lines of the "aliases" object
_help_topics_read() {
    local line in=
    local match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == *'"aliases"'* ]]; then
            in=1
        elif [[ -n $in ]]; then
            [[ $line == *\}* ]] && break
            [[ $line =~ '"([^"]+)": *"([^"]+)"' ]] && reply+=("${match[1]}:$match[2]")
        fi
    done
}

_help_topics() {
    local -a reply
    local file=$my_notes_path/scripts/help_data.json
    [[ -r $file ]] || return 1
    custom_completion_cached "help topics" $file -- _help_topics_read $file
    _describe -t topics 'topic' reply
}

_help_sh() {
    _arguments '1:topic:_help_topics' '2:keyword (only the sections with it):(build clean run test install)'
}

_health_check() {
    local booleans='(true false)'
    _arguments \
        "(-p --print-dot-commands 1)"{-p,--print-dot-commands}"[print the dot commands (default false)]:print:$booleans" \
        "(-u --with-usage-prints 2)"{-u,--with-usage-prints}"[usage prints too (default true)]:print:$booleans" \
        "1:print the dot commands:$booleans" \
        "2:usage prints too:$booleans"
}

# the index of a model is its place among the MODELPATHS that exist
_llama_models() {
    local line
    local -a models=()
    local dir=$code_root_dir/code/ml/llama.cpp/build/bin
    for line in "${(@f)$(<$words[1])}"; do
        [[ $line == [[:space:]]#\"*.gguf\" ]] || continue
        line=${${line#*\"}%\"}
        line=${line/#\$HOME/$HOME}
        [[ $line == /* ]] || line=$dir/$line
        [[ -f $line ]] && models+=("$#models:${line:t:r}")
    done
    _describe -V -t models 'model' models
}

_llama() {
    _arguments \
        '1:command:((cli\:"chat in the terminal (chat)" server\:"a server on the network" local\:"a server on this PC (localhost)" list\:"the models found" help\:"print the help"))' \
        '2:model:_llama_models'
}

custom_completion_script _help_sh my_scripts/help.sh my_scripts/help_old.sh
custom_completion_script _health_check scripts/health_check.sh
custom_completion_script _llama my_scripts/llama.sh
