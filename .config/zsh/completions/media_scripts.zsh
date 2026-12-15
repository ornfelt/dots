# The ffmpeg / subtitle scripts of {my_notes_path}/scripts/files/media_scripts, rename_recordings.sh
# (scripts/files) and stack_mp4.py / stack_mp4_v2.py (scripts).
#
#   convert_videos.sh --codec <Tab>       reencode, copy, auto
#   set_default_audio.sh -n <Tab>         the dirs
#
# The shell scripts read an option's value from the next word only, so no --option=value for them.

_media_extensions() {
    _sequence compadd - mkv mp4 avi flv m4v mov webm
}

_media_find_specs=(
    '(-s --source 1)'{-s,--source}'[the dir to scan, as the positional]:dir:_files -/'
    '(-e --extensions)'{-e,--extensions}'[comma separated extensions]:extensions:_media_extensions'
    '--sort[sort the dirs]:order:((name\:"alphabetical (the default)" count\:"most files first"))'
    '(-r --relative)'{-r,--relative}'[paths relative to the dir]'
    '(-q --quiet)'{-q,--quiet}'[no summary]'
    '(- *)'{-h,--help}'[print the help]'
)

_convert_videos() {
    _arguments \
        '(-s --source 1)'{-s,--source}'[the dir to scan, as the positional]:dir:_files -/' \
        '(-e --extensions)'{-e,--extensions}'[comma separated (default avi,mkv,flv)]:extensions:_media_extensions' \
        '(-r --replace --no-replace)'{-r,--replace}'[delete the original after a good conversion]' \
        '(-r --replace)--no-replace[keep the originals]' \
        '(--no-overwrite)--overwrite[convert again when the .mp4 exists]' \
        '(--overwrite)--no-overwrite[skip when the .mp4 exists]' \
        '(-c --codec)'{-c,--codec}'[what to do with the streams]:mode:((reencode\:"to H.264 + AAC" copy\:"stream copy, fast" auto\:"copy what is H.264 already (the default)"))' \
        '--crf[x264 quality, lower is better]:crf 0-51:(18 20 23 26)' \
        '--preset[x264 preset]:preset:(ultrafast superfast veryfast faster fast medium slow slower veryslow)' \
        '(--no-tv-compat)--tv-compat[force 8-bit yuv420p (the default)]' \
        '(--tv-compat)--no-tv-compat[allow 10-bit output]' \
        '(-j --jobs)'{-j,--jobs}'[parallel conversions]:jobs:(1 2 3 4)' \
        '(-n --dry-run)'{-n,--dry-run}'[show what would be done]' \
        '(-v --verbose -q --quiet)'{-v,--verbose}'[verbose ffmpeg output]' \
        '(-v --verbose -q --quiet)'{-q,--quiet}'[no log lines of the script]' \
        '(-l --log)'{-l,--log}'[also log to this file]:log file:_files' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-s --source)1:dir to scan:_files -/'
}

_extract_subtitles() {
    _arguments \
        '(-s --source 1)'{-s,--source}'[the dir to scan, as the positional]:dir:_files -/' \
        '(-L --lang)'{-L,--lang}'[the preferred track language (default eng)]:ISO 639-2 code:(eng swe jpn spa fre ger)' \
        '(--no-fallback)--fallback[take the first text track when there is none]' \
        '(--fallback)--no-fallback[skip the file when there is none]' \
        '(-a --all)'{-a,--all}'[extract every text track]' \
        '(--no-overwrite)--overwrite[extract again when the .vtt exists]' \
        '(--overwrite)--no-overwrite[skip when the .vtt exists]' \
        '(-j --jobs)'{-j,--jobs}'[parallel extractions]:jobs:(1 2 3 4)' \
        '(-n --dry-run)'{-n,--dry-run}'[show what would be done]' \
        '(-v --verbose -q --quiet)'{-v,--verbose}'[verbose ffmpeg output]' \
        '(-v --verbose -q --quiet)'{-q,--quiet}'[no log lines of the script]' \
        '(-l --log)'{-l,--log}'[also log to this file]:log file:_files' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-s --source)1:dir to scan:_files -/'
}

_find_bad_pixfmt() {
    _arguments $_media_find_specs \
        '(-a --all)'{-a,--all}'[report the good ones too]' \
        '--format[the output]:format:(pretty simple csv)' \
        '(-o --output)'{-o,--output}'[also write the report to this file]:file:_files' \
        '(-s --source)1:dir to scan:_files -/'
}

_find_video_dirs() {
    _arguments $_media_find_specs \
        '--min[only dirs with at least this many files]:count:(1 2 5 10)' \
        '--format[the output]:format:((pretty simple\:"bare paths" csv null\:"NUL separated, for xargs -0"))' \
        '(-l --log)'{-l,--log}'[also log to this file]:log file:_files' \
        '(-s --source)1:dir to scan:_files -/'
}

_find_reencoded() {
    _arguments \
        '(-p --path 1)'{-p,--path}'[the dir or file, as the positional]:path:_files' \
        '(-e --extensions)'{-e,--extensions}'[comma separated extensions]:extensions:_media_extensions' \
        '--case-sensitive[match the extensions exactly]' \
        '(-r --recursive --no-recursive)'{-r,--recursive}'[the subdirs too (the default)]' \
        '(-r --recursive)--no-recursive[only the files in the dir]' \
        '(-j --jobs)'{-j,--jobs}'[files probed in parallel]:jobs:(1 2 4 8)' \
        '--surround-min[lowest good AAC bitrate for more than 2 channels]:kbps:(256 320 384)' \
        '--stereo-min[lowest good AAC bitrate for 1 or 2 channels]:kbps:(96 128 160)' \
        '(-b --only-bad -a --all)'{-b,--only-bad}'[only the files with BAD findings]' \
        '(-b --only-bad -a --all)'{-a,--all}'[the files without findings too]' \
        '--csv[also write the findings to this file]:csv file:_files' \
        '(-q --quiet)'{-q,--quiet}'[no progress]' \
        '--show-cmd[print an equivalent command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-p --path)1:dir or file:_files'
}

# The index of the track to make the default, counted from 1
_media_track_index() {
    _wanted tracks expl 'track number' compadd - 1 2 3 4 5 6
}

# fix_streams.sh, set_default_audio.sh, set_default_sub.sh, tv_swap.sh
_media_dir_scripts() {
    local script=${words[1]:t}
    local -a specs=(
        '(-n --dry-run)'{-n,--dry-run}'[show what would be done]'
        '(- *)'{-h,--help}'[print the help]' '1:dir:_files -/'
    )
    [[ $script != tv_swap.sh ]] && specs+=(
        '(-r --replace)'{-r,--replace}'[replace the originals]'
        '(-d --debug-cmd)'{-d,--debug-cmd}'[print the ffmpeg commands]'
    )
    [[ $script == set_default_* ]] && specs+=('2:track number:_media_track_index')
    [[ $script == set_default_sub.sh ]] && specs+=('(-y --yes)'{-y,--yes}'[no confirmation]')
    _arguments $specs
}

_mediainfo_script() {
    _arguments \
        '(-v --validate-only)'{-v,--validate-only}'[only check whether a TV can play it]' \
        '(-d --debug-cmd)'{-d,--debug-cmd}'[print the commands]' \
        '(-q --quiet)'{-q,--quiet}'[less output]' \
        '(-o --output)'{-o,--output}'[also write to this file]:file:_files' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:video or dir:_files'
}

_vtt_clean() {
    _arguments \
        '(-n --dry-run)'{-n,--dry-run}'[show what would be deleted]' \
        '(-d --dir 1)'{-d,--dir}'[the dir, as the positional]:dir:_files -/' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-d --dir)1:dir:_files -/'
}

_clean_vtts() {
    _arguments '(-n --dry-run)'{-n,--dry-run}'[show what would be done in the cwd]' \
        '(- *)'{-h,--help}'[print the help]'
}

_convert_10bit() {
    _arguments '--replace[replace the originals]' '(- *)'{-h,--help}'[print the help]' '1:dir:_files -/'
}

_shift_vtt() {
    _arguments $_py_help_spec \
        '--delay=[seconds to move the cues, negative is earlier]:seconds:' \
        '1:input .vtt:_files -g "*.vtt(-.)"' '2:output .vtt:_files -g "*.vtt(-.)"'
}

_stack_mp4() {
    local -a specs=(
        '(-o --output)'{-o+,--output=}'[the image (default stacked.png)]:png or jpg:_files -g "*.(png|jpg)(-.)"'
        '--max-frames=[read at most this many frames]:frames:(500 1000 2000 5000)'
        '--every=[use every Nth frame]:step:(1 2 3 5)'
        '--top=[keep this share of the sharpest frames]:percent:(5 10 20 50)'
        '--crop=[crop to this region]:x,y,w,h:'
        '--scale=[scale the frames, for speed]:factor:(0.25 0.5 1.0)'
        '--sharpen[a mild unsharp mask at the end]'
        $_py_help_spec '1:video:_files -g "*.(#i)(mp4|mov|avi|mkv)(-.)"'
    )
    [[ ${words[1]:t} == *_v2.py ]] && specs+=('--no-align[no alignment, faster]')
    _arguments $specs
}

_rename_recordings() {
    _arguments '1:recordings dir:_files -/'
}

() {
    local dir=files/media_scripts
    custom_completion_script _convert_videos $dir/convert_videos.sh
    custom_completion_script _extract_subtitles $dir/extract_subtitles.sh
    custom_completion_script _find_bad_pixfmt $dir/find_bad_pixfmt.sh
    custom_completion_script _find_video_dirs $dir/find_video_dirs.sh
    custom_completion_script _find_reencoded $dir/find_reencoded.sh
    custom_completion_script _media_dir_scripts $dir/fix_streams.sh $dir/set_default_audio.sh \
        $dir/set_default_sub.sh $dir/tv_swap.sh
    custom_completion_script _mediainfo_script $dir/mediainfo.sh
    custom_completion_script _vtt_clean $dir/vtt_clean.sh
    custom_completion_script _clean_vtts $dir/clean_vtts.sh
    custom_completion_script _convert_10bit $dir/convert_10bit_mp4_to_tv.sh
    custom_completion_script _shift_vtt $dir/shift_vtt.py
}
custom_completion_script _stack_mp4 scripts/stack_mp4.py scripts/stack_mp4_v2.py
custom_completion_script _rename_recordings files/rename_recordings.sh
