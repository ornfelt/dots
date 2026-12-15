# Options without dashes, as the game launch scripts take them: words (vk, win, dev) and name=value
# in any order.
#
#   _word_options <spec>...
#     'word:description'                  a word, offered until it is on the line
#     'name=:description'                 a name=, its value is free text
#     'name=:description::<action>'       ... its values: (a b c), or a function to call with its args

_word_options() {
    local spec name description action key
    local -a plain=() valued=()
    [[ $PREFIX == *=* ]] && key=${${(L)PREFIX%%=*}##-#}
    for spec in "$@"; do
        name=${spec%%:*}
        description=${spec#*:}
        if [[ $name != *= ]]; then
            (( ${words[(I)$name]} )) || plain+=("$name:$description")
            continue
        fi
        action=
        [[ $description == *::* ]] && action=${description#*::}
        description=${description%%::*}
        if [[ -z $key ]]; then
            valued+=("$name:$description")
        elif [[ $key == ${name%=} ]]; then
            compset -P 1 '*='
            if [[ $action == \(*\) ]]; then
                _wanted values expl "$description" compadd -V values -- ${=${action#\(}%\)}
            elif [[ -n $action ]]; then
                ${=action}
            else
                _message -e values "$description"
            fi
            return
        fi
    done
    [[ -n $key ]] && return 1
    # not the tag options: _describe hides those until a - is typed
    _describe -V -t words 'option' plain
    _describe -V -t values 'option with a value' valued -S ''
}

# the gfx words the launchers share (devices, windows of this OS)
typeset -ga _word_gfx_options=(
    'gl4:gfx device OpenGL 4' 'gl3:gfx device OpenGL 3.3' 'gles3:gfx device OpenGL ES 3'
    'vk:gfx device Vulkan (vulkan)' 'x11:gfx window x11 (the default)' 'glfw:gfx window GLFW'
    'sdl:gfx window SDL'
)
typeset -ga _word_common_options=(
    'print:print the bash line of this run only (onlyprint, showcmd)' 'help:print the help'
)

# the first word of those scripts
_word_run_commands() {
    local -a commands=('run:start it, with the options after it' 'help:print the help')
    _describe -t commands 'command' commands
}

# the dirs in a dir, with a file in them when $2 is given
_word_dirs() {
    local -a dirs=($1/*(N-/:t))
    [[ -n $2 ]] && dirs=($1/*/$2(N:h:t))
    _wanted dirs expl 'dir' compadd -- $dirs
}
