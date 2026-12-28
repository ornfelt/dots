# Tools of {my_notes_path}/scripts/wow: cleanup_addons.py, cleanup_blizzard_addons.py,
# file_server/mpq_server.py and clean_non_pngs.sh, handy_notes_coords/handy_notes_coords_v2.py,
# mpq/compare_mpq_exports.py and link_mpq_export.py, scrape_sets.py, web_wow/add_web_wow_entries.py, wowbot.sh.
#
#   cleanup_addons.py <Tab>                the installed addons
#   mpq_server.py --expansion <Tab>

# The addons in --wow-dir's client, else in $wow_dir's. Blizzard's own are protected by the script
_cleanup_addons_names() {
    local dir=${${(Q)opt_args[--wow-dir]}/#\~/$HOME}
    local -a addons=(${dir:-$wow_dir}/Interface/AddOns/*(N-/:t))
    addons=(${addons:#(#i)blizzard_*})
    _wanted addons expl 'addon (or a wildcard)' compadd -- $addons
}

_cleanup_addons() {
    local -a specs=(
        '--wow-dir=[the client (default $wow_dir)]:client:_wow_data_client_dirs'
        '(-n --dry-run)'{-n,--dry-run}'[only show what would be removed]'
        '(-y --yes)'{-y,--yes}'[no confirmation]'
        '(-k --keep-settings)'{-k,--keep-settings}'[keep the SavedVariables and AddOns.txt entries]'
        '(-v --verbose)'{-v,--verbose}'[print every file]'
        $_py_help_spec
    )
    if [[ ${words[1]:t} == cleanup_addons.py ]]; then
        specs+=('(-l --list)'{-l,--list}'[list the installed addons]' '*:addon:_cleanup_addons_names')
    else
        specs+=('--no-mpq[do not look in the MPQs]')
    fi
    _arguments $specs
}

_notes_mpq_server() {
    _arguments '--localhost[listen on localhost only]' \
        '--expansion=[the gameplay data (default exp.txt)]:expansion:_wow_expansions' $_py_help_spec
}

_clean_non_pngs() {
    _arguments '1:mode:((dry\:"list them only (the default)" wet\:"delete them"))'
}

_handy_notes_lua() {
    local -a files=($wow_dir/WTF/Account/*/SavedVariables/HandyNotes.lua(N.))
    _wanted files expl 'HandyNotes.lua' compadd -f -- $files
    _files -g '*.lua(-.)'
}

_handy_notes_coords() {
    _arguments \
        '--handy=[the saved variables to read]:HandyNotes.lua:_handy_notes_lua' \
        '--bounds=[the bounds of the zones]:tsv file:_files -g "*.tsv(-.)"' \
        '(--no-details)--details[icon, title and text too (the default)]' \
        '(--details)--no-details[only zone and position]' \
        '(--no-swap-xy)--swap-xy[swapped axes (the default)]' \
        '(--swap-xy)--no-swap-xy[the standard axes]' \
        '(--no-gen-teleports)--gen-teleports[GM teleport commands (the default)]' \
        '(--gen-teleports)--no-gen-teleports[no teleport commands]' \
        '--teleport-count=[random nodes per zone]:count:(1 2 5 10)' \
        '--seed=[the random seed (0 = none)]:seed:(0 1 42)' \
        $_py_help_spec
}

_compare_mpq_exports() {
    _arguments \
        '--left=[the first dir, as the positional]:export dir:_files -/' \
        '--right=[the second dir, as the positional]:export dir:_files -/' \
        '(-m --mode -f --full)'{-m+,--mode=}'[what to compare]:mode:((names\:"which files exist (the default)" full\:"size and content too"))' \
        '(-m --mode -f --full)'{-f,--full}'[compare size and content too]' \
        '--case-sensitive[compare the paths exactly]' \
        '--no-recursive[only the files in the dirs]' \
        '*--include=[only paths that match this glob]:glob:("dbfilesclient/*" "interface/*" "world/*")' \
        '*--exclude=[leave out paths that match this glob]:glob:("*.wav" "*.mp3")' \
        '--no-default-exclude[compare what is left out by default too]' \
        '--threads=[hashing threads]:threads:(1 4 8 16)' \
        '(--all)--max-list=[paths printed per category]:count:(10 50 200)' \
        '(--max-list)--all[print every path]' \
        '--report=[also write the full report here]:file:_files' \
        $_show_cmd_specs $_py_help_spec '*:export dir:_files -/'
}

_link_mpq_export() {
    _arguments \
        '(1)--source=[the dir to replace, as the first positional]:export dir:_files -/' \
        '(2)--target=[the dir to keep and link to, as the second positional]:export dir:_files -/' \
        '(-n --check -y --yes)'{-n,--check}'[only check, no question and no change]' \
        '(-n --check -y --yes)'{-y,--yes}'[answer yes to the question]' \
        '--threads=[hashing threads]:threads:(1 4 8 16)' \
        '--max-list=[paths printed per category]:count:((0\:"every one" 10 50 200))' \
        $_show_cmd_specs $_py_help_spec '1:dir to replace:_files -/' '2:dir to keep:_files -/'
}

_scrape_sets() {
    _arguments \
        '--label=[the title of the set (needed)]:label:("shaman t6\:")' \
        '(--html-file)--url=[the page of the item set]:url:' \
        '(--url)--html-file=[a saved page]:html file:_files -g "*.(html|htm)(-.)"' \
        '--lang=[the language of the output]:language:(cs c)' $_py_help_spec
}

_add_web_wow_entries() {
    _arguments \
        '--dbc-dir=[the dbc dumps (default my_wow/dbc_dumps_bkp)]:dir:_files -/' \
        '--wow-mpq-dir=[the extracted MPQs (default $wow_mpq_dir)]:dir:_files -/' \
        $_py_help_spec '1:part of a model path:'
}

_wowbot() {
    _arguments '1:mode:((remote\:"start it for remote control"))'
}

custom_completion_script _cleanup_addons wow/cleanup_addons.py wow/cleanup_blizzard_addons.py
custom_completion_script _notes_mpq_server file_server/mpq_server.py
custom_completion_script _clean_non_pngs file_server/clean_non_pngs.sh
custom_completion_script _handy_notes_coords handy_notes_coords/handy_notes_coords_v2.py
custom_completion_script _compare_mpq_exports mpq/compare_mpq_exports.py
custom_completion_script _link_mpq_export mpq/link_mpq_export.py
custom_completion_script _scrape_sets wow/scrape_sets.py
custom_completion_script _add_web_wow_entries web_wow/add_web_wow_entries.py
custom_completion_script _wowbot wow/wowbot.sh
