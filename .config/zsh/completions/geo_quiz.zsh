# The scripts of the GeoQuest site ({code_root_dir}/dev/js/my_js/geo-quiz) that the phone app
# (geo-quiz-android, android_tools.zsh) and pc_remote's /geoquiz routes run: scripts/export-app-data.js
# (the phone's data bundle and the app's test fixtures), scripts/stats-sync.js (played games into a
# "bump stats" commit) and scripts/playtest.py (Playwright plays every map in every mode). The node
# scripts' options mirror their parseArgs() (each value is the next word); playtest.py's are read from
# its argparse (_py_argparse). words[1] is the script's full path, so any clone of the site works.
#
#   node scripts/export-app-data.js -<Tab>                the options (the positional: the out dir)
#   node scripts/stats-sync.js <Tab>                      preview / sync / check (COMMANDS and the header)
#   node scripts/stats-sync.js sync --base-commit <Tab>   the last commits of stats.json
#   python scripts/playtest.py --map <Tab>                the regions of src/data/regions.js, all / random / none
#   python scripts/playtest.py --mode <Tab>               its MODES, all / random

typeset -ga _geo_quiz_common=(
    '(- *)'{-h,--help}'[print the help]'
    '(-n --dry-run)'{-n,--dry-run}'[say what would be done, change nothing]'
    '(-d --show-cmd --debug)'{-d,--show-cmd,--debug}'[print the equivalent shell command and stop]'
    '--json[the result as json on stdout (the progress on stderr)]'
)

_geo_quiz_export() {
    _arguments \
        '(-o --out 1)'{-o,--out}'[the bundle dir, as the positional (default .cache/app-data/geoquest-data)]:dir:_files -/' \
        '(-f --fixtures)'{-f,--fixtures}'[also write the app'\''s JVM test fixtures into this dir]:dir:_files -/' \
        '--refresh-flags[download every flag again]' \
        '--offline[no downloads\: uncached flags are listed as missing]' \
        '--force[export even when the inputs are unchanged]' \
        '(-c --check)'{-c,--check}'[is the export current? (exit 0 yes, 3 no; nothing written)]' \
        $_geo_quiz_common \
        '(-o --out)1:bundle dir:_files -/'
}

# reply = stats-sync.js's COMMANDS, each with its line of the header ("//   preview  what a sync ...")
_geo_quiz_commands_read() {
    local line match mbegin mend
    local -A about=()
    local -a names=()
    for line in "${(@f)$(<$1)}"; do
        if [[ $line =~ '^//   ([a-z]+)  +(.+)$' ]]; then
            about[$match[1]]=$match[2]
        elif [[ $line =~ '^const COMMANDS = \[(.*)\]' ]]; then
            names=(${(s:, :)match[1]//\'/})
        fi
    done
    reply=()
    for line in $names; do reply+=("$line:${about[$line]}"); done
}

_geo_quiz_commands() {
    local -a reply
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "geo-quiz commands $words[1]" $words[1] -- _geo_quiz_commands_read $words[1]
    _describe -V -t commands 'command' reply
}

# --base-commit: the last commits that changed the checkout's stats.json, with date and subject
_geo_quiz_stats_commits() {
    local -a commits
    commits=(${(f)"$(git -C ${words[1]:A:h:h} log -n 20 --format='%h:%ad %s' --date=short -- stats.json 2>/dev/null)"})
    _describe -V -t commits 'commit' commits
}

_geo_quiz_stats_sync() {
    _arguments \
        '(-r --repo 2)'{-r,--repo}'[the geo-quiz dir of the checkout to sync, as the positional]:dir:_files -/' \
        '(-g --games)'{-g,--games}'[a json file of the phone'\''s games to apply]:games:_files -g "*.json(-.)"' \
        '(-s --source)'{-s,--source}'[whose games --games are, for the commit body\: phone (<model>)]:source:' \
        '--sync-id[the phone'\''s sync id (a retry with it applies the games once)]:id:' \
        '--base-commit[the commit the phone'\''s stats came from]:commit:_geo_quiz_stats_commits' \
        '--no-push[commit, do not push]' \
        '--allow-down[commit totals that went down (a clear) on purpose]' \
        $_geo_quiz_common \
        '1:command:_geo_quiz_commands' \
        '(-r --repo)2:geo-quiz dir:_files -/'
}

# reply = the region ids of src/data/regions.js's CONTINENTS, with their English names
_geo_quiz_regions_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ "\\{ id: '([a-zA-Z]+)', name: \\{ en: '([^']+)'" ]] && reply+=("$match[1]:$match[2]")
    done
}

# playtest.py --map: the regions, then the words for several
_geo_quiz_regions() {
    local -a reply
    local file=${words[1]:A:h:h}/src/data/regions.js
    [[ -r $file ]] && custom_completion_cached "geo-quiz regions $file" $file -- _geo_quiz_regions_read $file
    reply+=('all:every region' 'random:one at random (the default)' 'none:no games (the --regions / --sync checks only)')
    _describe -V -t regions 'region' reply
}

# playtest.py --mode: its MODES, then all / random
_geo_quiz_modes() {
    local mode
    local -a reply modes=()
    [[ -r $words[1] ]] && custom_completion_cached "py words MODES $words[1]" $words[1] -- _py_words_read MODES $words[1]
    for mode in $reply; do modes+=("$mode:$mode mode"); done
    modes+=('all:every mode' 'random:one at random (the default)')
    _describe -V -t modes 'mode' modes
}

_geo_quiz_playtest() {
    _py_argparse --map=_geo_quiz_regions --mode=_geo_quiz_modes \
        '--url=((http\://localhost\:3000\:"the dev server (the default)" http\://127.0.0.1\:5173\:"vite'\''s own default port"))'
}

custom_completion_script _geo_quiz_export geo-quiz/scripts/export-app-data.js
custom_completion_script _geo_quiz_stats_sync geo-quiz/scripts/stats-sync.js
custom_completion_script _geo_quiz_playtest geo-quiz/scripts/playtest.py
