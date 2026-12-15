# wow_brawl ({code_root_dir}/dev/wow/my_wow/c/wow_brawl): its options, and values read from its
# data/ (maps, gear, kits, weapons, abilities) and wow_brawl.conf.example (--set's keys).
# The options mirror src/app/brawl_args.c (wow_brawl -h).
#
#   ./wow_brawl --map <Tab>         the maps of data/maps.json (key, name and type)
#   ./wow_brawl -m bow --kit <Tab>  the kits of data/kits (their mode in the help)
#   ./wow_brawl --set <Tab>         the wow_brawl.conf keys (key=)

typeset -g _wow_brawl_project=dev/wow/my_wow/c/wow_brawl
typeset -ga _wow_brawl_markers=(data/maps.json wow_brawl.conf.example)

# data/maps.json: a map's line holds its key, name, id, directory and type (its spawns' lines no id)
_wow_brawl_maps() {
    local REPLY line key name id type
    local -a values=()
    if custom_completion_root $_wow_brawl_project $_wow_brawl_markers && [[ -f $REPLY/data/maps.json ]]; then
        for line in "${(@f)$(<$REPLY/data/maps.json)}"; do
            [[ $line =~ '"key": *"([^"]+)", *"name": *"([^"]+)", *"id": *([0-9]+), *"directory"' ]] || continue
            key=$match[1] name=$match[2] id=$match[3] type=
            [[ $line =~ '"type": *"([^"]+)"' ]] && type="$match[1], "
            values+=("$key:$name ($type$id)")
        done
    fi
    _describe -t maps 'map' values
}

# data/weapons.json: the staves (magic) and bows (bow) by id, their names in the help
_wow_brawl_weapons() {
    local REPLY line kind=
    local -a values=()
    if custom_completion_root $_wow_brawl_project $_wow_brawl_markers && [[ -f $REPLY/data/weapons.json ]]; then
        for line in "${(@f)$(<$REPLY/data/weapons.json)}"; do
            if [[ $line == *'"staves"'* ]]; then
                kind='staff, magic'
            elif [[ $line == *'"bows"'* ]]; then
                kind=bow
            elif [[ $line =~ '"id": *([0-9]+), *"name": *"([^"]+)"' ]]; then
                values+=("$match[1]:$match[2] ($kind)")
            fi
        done
    fi
    _describe -t weapons 'weapon (id)' values
}

_wow_brawl_data_dir() {
    local REPLY
    custom_completion_root $_wow_brawl_project $_wow_brawl_markers || return 1
    _wow_json_dir_describe $1 $2 $REPLY/data/$3
}

_wow_brawl_gear() { _wow_brawl_data_dir gear 'gear preset' gear }
_wow_brawl_kits() { _wow_brawl_data_dir kits 'kit' kits }

_wow_brawl_abilities() {
    local -a values=('none:no attack (the default)')
    _describe -t none 'no ability' values
    _wow_brawl_data_dir abilities 'ability' abilities
}

# --set's keys: every "key = value" line of wow_brawl.conf.example, its comment line above as the help
_wow_brawl_settings() {
    local REPLY line comment=
    local -a values=()
    if custom_completion_root $_wow_brawl_project $_wow_brawl_markers && [[ -f $REPLY/wow_brawl.conf.example ]]; then
        for line in "${(@f)$(<$REPLY/wow_brawl.conf.example)}"; do
            if [[ $line =~ '^[[:space:]]*#[[:space:]]?(.*)$' ]]; then
                comment=$match[1]
            elif [[ $line =~ '^[[:space:]]*([A-Za-z0-9_]+)[[:space:]]*=' ]]; then
                values+=("$match[1]=:$comment")
                comment=
            else
                comment=
            fi
        done
    fi
    _describe -t settings 'wow_brawl.conf key' values -S ''
}

_wow_brawl_races() {
    local -a values=(
        'human:Alliance' 'dwarf:Alliance' 'nightelf:Alliance' 'gnome:Alliance' 'draenei:Alliance'
        'orc:Horde' 'undead:Horde (the default)' 'tauren:Horde' 'troll:Horde' 'bloodelf:Horde'
    )
    _describe -t races 'race' values
}

_wow_brawl_crosshairs() {
    local -a values=(
        'cross:the magic default' 'dot:a dot' 'circle:a circle'
        'ranging:the bow default - drop ticks at 20, 40, 60 yards' 'none:no crosshair'
    )
    _describe -t crosshairs 'crosshair' values
}

_wow_brawl_capture() {
    local -a values=('3,6:two PNGs' '1\:6\:1:a PNG every second from 1 to 6 s' '1,2.5,4\:10\:2:a list and a range')
    _describe -t times 'capture times' values
}

_wow_brawl() {
    local -a reply
    gfx_completion_specs window device resolution windowed fullscreen no-vsync
    _arguments -s -S $reply \
        '(-m --mode)'{-m+,--mode=}'[the game mode (default magic)]:mode:((magic\:"third person, staves (the default)" bow\:"first person, bows"))' \
        '--name=[the name of the player (up to 24 characters; default Brawler)]:name' \
        '--map=[a Map.dbc id or a data/maps.json key or name (default outland)]:map:_wow_brawl_maps' \
        '--pos=[spawn point in WoW world coordinates, x,y or x,y,z (default the map spawn)]:position' \
        '--facing=[the spawn facing in degrees, 0 west, 90 south]:degrees:(0 90 180 270)' \
        '(--map-overlay --no-map-overlay)--map-overlay[the world map over the spawn screen picture (the default)]' \
        '(--map-overlay --no-map-overlay)--no-map-overlay[no world map over the spawn screen picture]' \
        '--race=[the race (default undead)]:race:_wow_brawl_races' \
        '--gender=[male or female]:gender:(male female)' \
        '--appearance=[skin, face, hair style, hair colour, facial hair (0-255 each)]:appearance:(0,0,0,0,0)' \
        '(--helm --no-helm)--helm[the helm drawn (the default)]' \
        '(--helm --no-helm)--no-helm[the helm hidden, the hair showing]' \
        '--gear=[a data/gear preset (default the first of the mode)]:gear preset:_wow_brawl_gear' \
        '--weapon=[a staff (magic) or bow (bow) of data/weapons.json, by id or name]:weapon:_wow_brawl_weapons' \
        '--kit=[a data/kits preset of the mode (default fire or archer)]:kit:_wow_brawl_kits' \
        '--bots=[the bots (default monsters)]:bots:((monsters\:"mostly melee mobs (the default)" players\:"free-for-all playerbots" dummy\:"target dummies that never die" none\:"no bots"))' \
        '--monsters=[monsters alive at once (default 8)]:count:(1 5 8 16)' \
        '--boss-chance=[a boss per spawn, 0..1 or a percentage (default 0.1)]:chance:(0 0.1 0.5 1)' \
        '--playerbots=[free-for-all bots (default 5)]:count:(1 3 5 10)' \
        '(--bot-names --no-bot-names)--bot-names[the names of the playerbots over their heads (the default)]' \
        '(--bot-names --no-bot-names)--no-bot-names[no names over the playerbots]' \
        '(--bot-combos --no-bot-combos)--bot-combos[the playerbots reach for the element combos (the default)]' \
        '(--bot-combos --no-bot-combos)--no-bot-combos[the playerbots without the element combos]' \
        '(--nav --no-nav)--nav[the bots move along the nav paths of the map (the default)]' \
        '(--nav --no-nav)--no-nav[the bots move straight]' \
        '--nav-data=[the nav data dir (default cache/nav, else the own of the TbcNav dll)]:nav data dir:_files -/' \
        '--difficulty=[easy, normal or hard (default normal)]:difficulty:(easy normal hard)' \
        '--respawn=[seconds before the dead come back (1 - 120, default 5)]:seconds:(1 5 10 30)' \
        '(--god --no-god)--god[god mode, every hit taken, never dying]' \
        '(--god --no-god)--no-god[no god mode (the default)]' \
        '--speed=[your and the playerbots speed over the WoW one, 0.5..3 (default 1.5)]:factor:(0.5 1 1.5 2 3)' \
        '--monster-speed=[the monsters speed over their kinds, 0.5..3 (default 1)]:factor:(0.5 1 1.5 2 3)' \
        '--dummies=[target dummies at the start, 1..16 (default 1; G adds one)]:count:(1 2 4 8 16)' \
        '--dummy-attack=[the dummies fire it at the player (a data/abilities key; default none)]:ability:_wow_brawl_abilities' \
        '(--music --no-music)--music[the zone music on]' \
        '(--music --no-music)--no-music[no zone music (the default)]' \
        '--view=[the camera at the start (default third for magic, first for the bow)]:view:(default third first)' \
        '--fov=[horizontal field of view at 16 by 9, 60..120 (default 90)]:degrees:(60 90 100 120)' \
        '--boom=[the third person camera distance, 1.5..12 (default 6.5)]:yards:(3 6.5 9 12)' \
        '--shoulder=[the third person camera right of the head, -2..2 (default 0.94)]:yards:(0 0.94 -0.94)' \
        '--sensitivity=[mouse sensitivity, 0.05..20 (default 1)]:factor:(0.5 1 2)' \
        '(--invert --no-invert)--invert[the mouse up looks down]' \
        '(--invert --no-invert)--no-invert[the mouse up looks up (the default)]' \
        '--crosshair=[the crosshair of both modes]:crosshair:_wow_brawl_crosshairs' \
        '--speedometer[the Quake 3 movement speedometer of wow]' \
        '--camera-kick=[the view kick at a release and a hard hit, 0 (off) .. 3 (default 1)]:scale:(0 1 2 3)' \
        '--screen-shake=[the camera shake from big impacts, 0 (off) .. 3 (default 1)]:scale:(0 1 2 3)' \
        '--no-feel[the game feel off - no hit marker, confirm sounds, kick, shake, damage indicator]' \
        '*--set=[any wow_brawl.conf key (key=value)]:setting:_wow_brawl_settings' \
        '(-p --path)'{-p+,--path=}'[the TBC install (else WOW_DATA, wow_tbc_dir, the default of wow)]:game dir:_files -/' \
        '(-c --config --no-config)'{-c+,--config=}'[another config file]:config file:_files' \
        '(-c --config --no-config)--no-config[neither read nor write the config file]' \
        '(-C --capture)'{-C+,--capture=}'[PNGs at these seconds after the world is ready, then quit]:capture times:_wow_brawl_capture' \
        '(-o --out)'{-o+,--out=}'[where the captures go (default captures/run)]:capture dir:_files -/' \
        '(-b --benchmark)'{-b+,--benchmark=}'[measure that many seconds of frames, print the fps, quit]:seconds:(10 20 60)' \
        '(-e --exit-after)'{-e+,--exit-after=}'[quit after that many seconds]:seconds:(5 10 30 60)' \
        '--check-data[check the data files against the DBCs of the install, no window]' \
        '--extract=[write files of the archives of the install into --out, no window]:archive files' \
        '--show-cmd[print the command that reproduces this run, run nothing]' \
        '--script=[play timed inputs as the player (docs/controls.md)]:script file:_files' \
        '(--menu --no-menu)--menu[the start flow screens even in a scripted, capture, benchmark or timed run]' \
        '(--menu --no-menu)--no-menu[no start flow, play at once with the last choices]' \
        '--capture-camera=[the camera fixed at x,y,z looking along facing and pitch]:x,y,z,facing,pitch' \
        '(- *)'{-h,--help}'[the help]'
}

custom_completion_register _wow_brawl wow_brawl wow_brawl.exe
