# The tools of anim ({code_root_dir}/dev/x/anim), the animated film made with Blender:
#
#   python tools/build.py <Tab>                  check, lookdev, preview, render, job, ...
#   python tools/build.py preview S0<Tab>        the shots of config/film.toml
#   python tools/build.py job <Tab>              the jobs in src/film/jobs
#   python tools/review_sheets.py strips --profile <Tab>
#   python tools/audio_tools.py <Tab>            audition, analyze, cues, cuesheet
#
# The options of build.py and review_sheets.py are read from their argparse, like all of
# fetch_audio.py (_repos.zsh).

# REPLY = the root, from the script
_anim_root() { REPLY=${words[1]:A:h:h} }

_anim_ids_read() { reply=(${(f)"$(grep -oP $1 $2 2>/dev/null)"}) }

_anim_shots() {
    local REPLY
    local -a reply
    _anim_root
    custom_completion_cached "anim shots" $REPLY/config/film.toml -- \
        _anim_ids_read '^id = "\KS\d+' $REPLY/config/film.toml
    _wanted -V shots expl 'shot' compadd -F words -a reply
}

_anim_profiles() {
    local REPLY
    local -a reply
    _anim_root
    custom_completion_cached "anim profiles" $REPLY/config/render.toml -- \
        _anim_ids_read '^\[profiles\.\K\w+' $REPLY/config/render.toml
    _wanted -V profiles expl 'render profile' compadd -a reply
}

_anim_characters() {
    local REPLY
    _anim_root
    local -a characters=($REPLY/src/film/cast/[^_]*.py(N:t:r))
    characters=(${${characters:#*_*}:#heads})
    _wanted characters expl 'character' compadd -F words -a characters
}

_anim_targets() {
    local REPLY command=${words[(r)(preview|render|turnaround|job|check|lookdev|animatic|final|all|audio)]}
    case $command in
        preview|render) _anim_shots ;;
        turnaround) _anim_characters ;;
        job)
            _anim_root
            local -a jobs=($REPLY/src/film/jobs/[^_]*.py(N:t:r))
            # job <name> [target]
            if [[ -n ${words[2,CURRENT-1][(r)(${(j:|:)~jobs})]} ]]; then
                _alternative 'shots:shot:_anim_shots' 'characters:character:_anim_characters'
            else
                _wanted jobs expl 'job' compadd -a jobs
            fi ;;
        *) _message "$command takes no targets" ;;
    esac
}

_anim_build() {
    _py_argparse 'targets=_anim_targets' '--profile=_anim_profiles' '--resolution=(854x480 1280x720 1920x1080)' \
        '--fps=(12 24)' '--scale=(25 50 100)' '--step=(1 2 4 8)' '--out=_files -/'
}

_anim_review_sheets() {
    _py_argparse 'shots=_anim_shots' '--profile=_anim_profiles' '--frames=_files -/' '--dest=_files -/'
}

_anim_audio_tools() {
    if (( CURRENT == 2 )); then
        local -a commands=(
            'audition:loudness and a spectrum picture per file' 'analyze:the peaks and the loudness of a mix'
            'cues:the cues of the film' 'cuesheet:write the cue sheet'
        )
        _describe -V -t commands 'command' commands
        return
    fi
    local command=$words[2]
    shift words
    (( CURRENT-- ))
    case $command in
        audition)
            _arguments '--all[every file of the manifest (the default without files)]' \
                '--start=[start at this second]:seconds:' '--dur=[this many seconds]:seconds:' \
                '--out=[the output dir]:output dir:_files -/' $_py_help_spec \
                '*:sound:_files -g "*.(wav|ogg|mp3|flac)"' ;;
        analyze)
            _arguments '--out=[the output dir]:output dir:_files -/' \
                '*--check[report the highest peak in these frames]:A-B:' $_py_help_spec \
                '1:mix:_files -g "*.(wav|ogg|mp3|flac|mp4)"' ;;
        cuesheet) _arguments '--manifest[write used_in of the manifest too]' $_py_help_spec ;;
        cues) _arguments $_py_help_spec ;;
    esac
}

custom_completion_script _anim_build anim/tools/build.py
custom_completion_script _anim_review_sheets anim/tools/review_sheets.py
custom_completion_script _anim_audio_tools anim/tools/audio_tools.py
