# wow ({code_root_dir}/dev/wow/my_wow/c/wow), the revamped client: its exe is client, so it
# completes only inside a wow tree (the typed exe or the cwd under it), and with fewer options in
# the older trees next to it (wow_client_new, wow_client, wc_*), else as _default.
# The options mirror client/app/args.c (client -h); plain getopt, short options only.
#
#   ./build/bin/client -x <Tab>   the devices gfx builds on this OS (_gfx.zsh)
#   ./client -C <Tab>             the capture scenes, read from client/app/capture_scenes.c
#   ./client -V <Tab>             the viewer kinds (m2:, char:, spell:, ...)

typeset -g _wow_project=dev/wow/my_wow/c/wow
typeset -ga _wow_markers=(client/app/args.c REVAMP_CHANGES.md)

# -V's kinds and their specs (client/viewer/viewer_spec.c)
_wow_viewer_kinds() {
    local -a values=(
        'm2\::<mpq path> - any M2, creature, doodad, skybox, spell effect (.mdx accepted)'
        'creature\::<CreatureDisplayInfo id> - a creature with its display textures'
        'char\::race,gender[,skin,face,hair,haircolor,facial][;items=<slot>:<id>,...][;mount=<id>][;anim=<name|id>]'
        'spell\::<[v]<SpellVisual id> | k<SpellVisualKit id> | s<Spell id> | mpq path>[@char:<char spec>]'
        'wmo\::<mpq path> - root + groups, doodad sets, portals, liquids, lights'
        'adt\::<Map_X_Y or mpq path> - one tile, terrain, liquids, doodads and WMOs'
        'wdt\::<map name or id> - tile presence grid shaded by the WDL heights'
        'wdl\::<map name or id> - low resolution world'
        'blp\::<mpq path> - a texture with its mips, alpha and format'
        'dbc\::<name> - the records (a browser in imgui builds)'
        'list\::<glob> - print the matching MPQ file names (no window)'
    )
    _describe -t viewer-kinds 'viewer kind' values -S ''
}

# -C's scenes: name and description from client/app/capture_scenes.c, and "list"
_wow_capture_scenes() {
    local REPLY line name=
    local -a values=('list:list the scenes')
    if custom_completion_root -m $_wow_project $_wow_markers && [[ -f $REPLY/client/app/capture_scenes.c ]]; then
        for line in "${(@f)$(<$REPLY/client/app/capture_scenes.c)}"; do
            if [[ $line =~ '\.name[[:space:]]*=[[:space:]]*"([^"]+)"' ]]; then
                [[ -n $name ]] && values+=("$name")
                name=$match[1]
            elif [[ -n $name && $line =~ '\.description[[:space:]]*=[[:space:]]*"(.*)",?[[:space:]]*$' ]]; then
                values+=("$name:${match[1]//\\\"/\"}")
                name=
            fi
        done
        [[ -n $name ]] && values+=("$name")
    fi
    _describe -t capture-scenes 'capture scene' values
}

_wow_realm_hosts() {
    local -a values=('127.0.0.1\:3724:a local realm server')
    _describe -t hosts 'realm server (host:port)' values
}

_wow_transports() {
    local -a values=('tcp_protobuf:TCP + protobuf' 'tcp_json:TCP + newline JSON' 'litenetlib:LiteNetLib (UDP)')
    _describe -t transports 'wc_server transport' values
}

# the clients before it, client/wow.c's getopt string: "hm:p:x:w:l:s:", with H: in wow_client and
# wow_client_new (its game server builds: G:T: too), "hx:w:" in wc_simple
_wow_old_client() {
    local REPLY match mbegin mend
    _script_completion_path $words[1]
    [[ $REPLY =~ '/my_wow/c/((wc|wow_client)[a-z0-9_]*)/' ]] || { _default "$@"; return }
    local tree=$match[1]
    local -a reply specs=()
    gfx_completion_specs -s device window
    specs=($reply '-h[show the help]')
    [[ $tree == wc_simple ]] || specs+=(
        '-m+[the map id to spawn in]:map id:_wow_map_ids'
        '-p+[the game path]:game dir:_files -/'
        '-l+[the locale]:locale:_wow_locales'
        '-s+[the boot screen]:screen:(FrameXML GlueXML)'
    )
    [[ $tree == wow_client* ]] && specs+=('-H+[the realm server and its port]:realm server:_wow_realm_hosts')
    [[ $tree == wow_client_new ]] && specs+=(
        '-G+[game server builds - the wc_server address (a host, its port optional)]:host:(127.0.0.1)'
        '-T+[game server builds - the wc_server transport]:transport:_wow_transports'
    )
    _arguments -s -S $specs
}

_wow_client() {
    local REPLY
    custom_completion_root -m $_wow_project $_wow_markers || { _wow_old_client "$@"; return }
    local -a reply
    gfx_completion_specs -s device window
    _arguments -s -S $reply \
        '-h[show the help]' \
        '-m+[the map id to spawn in (default 529, Arathi Basin)]:map id:_wow_map_ids' \
        '-p+[the game path (default WOW_DATA, else per OS)]:game dir:_files -/' \
        '-l+[the locale]:locale:_wow_locales' \
        '-s+[the boot screen]:screen:((FrameXML\:"the game (the default)" GlueXML\:"the login screen"))' \
        '-H+[the realm server and its port]:realm server:_wow_realm_hosts' \
        '-G+[game server builds - the wc_server address (a host, its port optional)]:host:(127.0.0.1)' \
        '-T+[game server builds - the wc_server transport]:transport:_wow_transports' \
        '*-V+[viewer mode, open one file - a kind and its spec (repeatable)]:viewer spec:_wow_viewer_kinds' \
        '-E+[with -V, export what is loaded to <dir> and exit (ENABLE_EXPORT builds)]:export dir:_files -/' \
        '-C+[render a capture scene and hold it ("-C list" lists them)]:capture scene:_wow_capture_scenes' \
        '-F+[render <frames> frames, print frame statistics and exit]:frames:(300 1000 3000)' \
        '-A+[the texture anisotropic filtering, 1 (off) to 16 (default 16)]:level:(1 2 4 8 16)'
}

custom_completion_register _wow_client client client.exe
