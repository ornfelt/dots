# check_custom_world_boss ($my_notes_path/sql/wow/check_custom_world_boss.py): checks the custom
# world boss sql (the copies, the up / down pair in a scratch schema, the live acore world db, in game
# with --in-game). The options mirror the script's argparse, as the .ps1 twin does.
#
#   python3 check_custom_world_boss.py <Tab>                    the options (the positional: an up sql)
#   python3 check_custom_world_boss.py --in-game --char <Tab>   the wotlk characters
#   python3 $my_notes_path/sql/wow/check_custom_world_boss.py --cmd-shell <Tab>   from any dir
#
# The characters are the `# <Name> (...)` headings of $my_notes_path/scripts/wow/char_setup_notes.txt
# (wow_char_setup's wotlk notes), cached until it changes.

typeset -g _check_custom_world_boss_notes=scripts/wow/char_setup_notes.txt

# reply = name:description of the notes' characters, lowercase as the script's default (jonas)
_check_custom_world_boss_chars_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        line=${line%$'\r'}
        [[ $line =~ '^# ([A-Za-z0-9_]+) \(([^)]*)\)' ]] && reply+=("${(L)match[1]}:$match[2]")
    done
}

_check_custom_world_boss_chars() {
    local -a reply
    local notes=$my_notes_path/$_check_custom_world_boss_notes
    [[ -n $my_notes_path && -r $notes ]] &&
        custom_completion_cached "check_custom_world_boss chars $notes" $notes -- _check_custom_world_boss_chars_read $notes
    _describe -t characters 'character' reply
}

_check_custom_world_boss() {
    _arguments \
        '(1)--sql=[the up script (named form of the positional)]:sql:_files -g "*.sql(-.)"' \
        '--down=[the down script (default customWorldBoss-down.sql next to the up script)]:sql:_files -g "*.sql(-.)"' \
        '--world-db=[the world database (default acore_world)]:db:((acore_world\:"the acore world db (the default)"))' \
        '--no-live[skip the live world db and the server logs]' \
        '--in-game[also spawn the creatures and run .startevent / .stopevent in game (wow_char_setup; a WITH_LUA build)]' \
        '--char=[the character for --in-game (default jonas)]:character:_check_custom_world_boss_chars' \
        '--log-dir=[the worldserver'\''s log dir (default\: the newest Server.log of the acore builds)]:dir:_files -/' \
        '--config=[config.txt with the mysql root user]:file:_files' \
        '--host=[the mysql host]:host:((127.0.0.1\:"this PC" localhost\:"this PC (socket on Linux)"))' \
        '--port=[the mysql port]:port:((3306\:"the mysql default"))' \
        '--show-cmd[print the equivalent commands instead of running]' \
        '--cmd-shell=[the shell for --show-cmd]:shell:((bash\:"bash (the default elsewhere)" powershell\:"PowerShell (the default on Windows)"))' \
        $_py_help_spec \
        '(--sql)1:up sql:_files -g "*.sql(-.)"'
}

custom_completion_script _check_custom_world_boss sql/wow/check_custom_world_boss.py
