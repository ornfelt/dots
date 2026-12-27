# pc_datasync ({my_notes_path}/scripts/bg/pc_datasync.py): its subcommands, options, items and
# locations. The shape is described in _lib.zsh; the options mirror pc_datasync.py's build_parser().
#
#   python3 pc_datasync.py <Tab>                           the subcommands (status, scan, fetch, sync, ...)
#   python3 pc_datasync.py sync <Tab>                      the items: local-config, wow-wtf:tbc, ...
#   python3 pc_datasync.py sync wow-wtf:tbc --from <Tab>   local, the PCs, hdd:<name>
#   python3 pc_datasync.py wow-<Tab>                       status's items (status is the default)
#   python3 $my_notes_path/scripts/bg/pc_datasync.py jobs --pc <Tab>   from any dir
#
# The values come from the tool's own files, as in the .ps1 twin: datasync/items.json and
# extraction_stamp.py's data sets (the items), $my_notes_path/env/pc_labels.txt (the PCs), the HDDs
# mounted here (.pc_datasync/hdd.json under /media*, /mnt, /run/media/$USER, two levels down, as
# hdds.py looks) and every HDD the tracking repo ($HOME/Documents/local/datasync/repo, or
# PC_DATASYNC_DIR) has a scan of, jobs.json (the job ids). Linux: `hdd name` offers the mount
# points where the .ps1 offers drive letters. The launcher is _runner_python_named: python's own
# completion stays for the other scripts of scripts/bg.

typeset -g _pc_datasync_script=pc_datasync.py
typeset -ga _pc_datasync_markers=($_pc_datasync_script datasync/items.json)
typeset -g _pc_datasync_hdd_file=.pc_datasync/hdd.json
zmodload -F zsh/stat b:zstat 2>/dev/null

# REPLY = the tool's dir: the root found (the cwd or a path on the line), else $my_notes_path/scripts/bg
_pc_datasync_root() {
    custom_completion_root -m '' $_pc_datasync_markers && return 0
    REPLY=${my_notes_path:+$my_notes_path/scripts/bg}
    [[ -n $REPLY && -e $REPLY/$_pc_datasync_script ]] && return 0
    REPLY=
    return 1
}

# REPLY = this PC's datasync dir, as env.datasync_dir(): PC_DATASYNC_DIR, else <local root>/datasync
_pc_datasync_dir() {
    REPLY=${PC_DATASYNC_DIR:-${PC_DATASYNC_LOCAL_ROOT:-$HOME/Documents/local}/datasync}
}

# REPLY = a cache stamp of the files: their names and modification times
_pc_datasync_stamp() {
    local -a times=()
    zstat -A times +mtime -- $@ 2>/dev/null
    REPLY="$*|${(j:,:)times}"
}

# reply = the item keys as _describe specs (families, then their variants: wow-wtf:tbc;
# wow-data:<set>_<os> from extraction_stamp.py's DATA_SETS and OS_COPY_SUFFIX, plus any_os),
# cached until items.json or extraction_stamp.py changes
_pc_datasync_item_specs() {
    reply=()
    local REPLY root items_file stamp_file line key
    _pc_datasync_root || return 1
    root=$REPLY
    items_file=${PC_DATASYNC_ITEMS:-$root/datasync/items.json}
    stamp_file=${root:h}/wow/extraction_stamp.py
    [[ -r $items_file ]] || return 1
    _pc_datasync_stamp $items_file $stamp_file
    local stamp=$REPLY
    local cache_key="pc_datasync|items|$items_file"
    local stamp_key="pc_datasync|items-stamp|$items_file"
    if [[ ${_custom_completion_cache[$stamp_key]} != $stamp ]]; then
        local -a sets=() suffixes=() keys=() specs=()
        local -A titles variants
        local -i in_sets=0 in_variants=0
        if [[ -r $stamp_file ]]; then
            for line in "${(@f)$(<$stamp_file)}"; do
                if [[ $line == 'DATA_SETS = ('* ]]; then
                    in_sets=1
                elif (( in_sets )) && [[ $line == ')'* ]]; then
                    in_sets=0
                elif (( in_sets )) && [[ $line =~ '^[[:space:]]*\("([A-Za-z0-9_]+)"' ]]; then
                    sets+=($match[1])
                elif [[ $line == 'OS_COPY_SUFFIX = '* ]]; then
                    # {OS_WINDOWS: "_win", OS_LINUX: "_linux"}: the words that start with _ and a letter
                    suffixes=(${(M)${=line//[^a-z_]/ }:#_[a-z]##})
                fi
            done
        fi
        (( $#suffixes )) || suffixes=(_win _linux)
        for line in "${(@f)$(<$items_file)}"; do
            if [[ $line =~ '^[[:space:]]*"key": "([^"]+)"' ]]; then
                key=$match[1]
                keys+=($key)
                in_variants=0
            elif [[ -z $key ]]; then
                continue
            elif [[ $line =~ '^[[:space:]]*"title": "([^"]*)"' ]]; then
                titles[$key]=$match[1]
            elif [[ $line =~ '"variants": \{' ]]; then
                in_variants=1
            elif (( in_variants )) && [[ $line =~ '^[[:space:]]*\},?[[:space:]]*$' ]]; then
                in_variants=0
            elif (( in_variants )) && [[ $line =~ '^[[:space:]]*"([^"]+)": \{' ]]; then
                variants[$key]+=" $match[1]"
            elif [[ $line =~ '"variants_from": "extraction_stamp"' ]]; then
                local set suffix
                for set in $sets; do
                    for suffix in $suffixes; do
                        variants[$key]+=" $set$suffix"
                    done
                done
            elif [[ $line =~ '"any_os": \[(.*)\]' ]]; then
                variants[$key]+=" ${match[1]//[^A-Za-z0-9_]/ }"
            fi
        done
        local title variant
        for key in $keys; do
            title=${titles[$key]:-$key}
            if [[ -n ${variants[$key]} ]]; then
                specs+=("$key:every $title")
                for variant in ${=variants[$key]}; do
                    specs+=("$key\\:$variant:$title - $variant")
                done
            else
                specs+=("$key:$title")
            fi
        done
        _custom_completion_cache[$cache_key]=${(pj:\n:)specs}
        _custom_completion_cache[$stamp_key]=$stamp
    fi
    reply=("${(@f)_custom_completion_cache[$cache_key]}")
}

# The items; the arguments are keys to leave out (config: local-config)
_pc_datasync_items() {
    local -a reply specs
    _pc_datasync_item_specs || { _message 'item (no pc_datasync dir found)'; return 1 }
    specs=($reply)
    local skip
    for skip in "$@"; do
        specs=(${specs:#${skip}:*})
    done
    _describe -t items 'item' specs
}

# reply = the PCs of $my_notes_path/env/pc_labels.txt (`<hash> -> <label> (<computer>)` under
# windows: / linux:) as _describe specs: the label, and the computer name where it differs; lines
# without a computer name (old PCs) are left out
_pc_datasync_pc_specs() {
    reply=()
    local file=${my_notes_path:+$my_notes_path/env/pc_labels.txt}
    [[ -n $file && -r $file ]] || return 1
    local REPLY
    _pc_datasync_stamp $file
    local stamp=$REPLY
    local cache_key="pc_datasync|pcs|$file"
    local stamp_key="pc_datasync|pcs-stamp|$file"
    if [[ ${_custom_completion_cache[$stamp_key]} != $stamp ]]; then
        local -a specs=()
        local line os= label computer
        for line in "${(@f)$(<$file)}"; do
            if [[ $line =~ '^[[:space:]]*([a-z]+):[[:space:]]*$' ]]; then
                os=$match[1]
            elif [[ $line =~ '->[[:space:]]*(.+[^[:space:]])[[:space:]]*\(([^)]+)\)[[:space:]]*$' ]]; then
                label=$match[1]
                computer=$match[2]
                specs+=("${label//:/\\:}:$computer, $os")
                [[ $computer != $label ]] && specs+=("${computer//:/\\:}:$label, $os")
            fi
        done
        _custom_completion_cache[$cache_key]=${(pj:\n:)specs}
        _custom_completion_cache[$stamp_key]=$stamp
    fi
    reply=("${(@f)_custom_completion_cache[$cache_key]}")
}

_pc_datasync_pcs() {
    local -a reply specs
    _pc_datasync_pc_specs || { _message 'pc (no pc_labels.txt)'; return 1 }
    specs=($reply)
    _describe -t pcs 'pc' specs
}

# reply = the mount points an HDD can be at: /media*, /mnt and /run/media/$USER, as hdds.py looks
# (from /proc/mounts: nothing on an HDD is listed to find them)
_pc_datasync_mount_points() {
    reply=()
    local line mount
    [[ -r /proc/mounts ]] || return 1
    for line in "${(@f)$(</proc/mounts)}"; do
        mount=${${(s: :)line}[2]}
        mount=${mount//\\040/ }
        [[ $mount == (/media*|/mnt|/mnt/*|/run/media/*) ]] && reply+=($mount)
    done
}

# reply = the HDD names as _describe specs (hdd\:<name>): the ones mounted here and every HDD the
# tracking repo holds a scan of (scans/hdd.<name>.tsv on any branch, cached until a ref moves)
_pc_datasync_hdd_specs() {
    local -A names
    local mount name text
    _pc_datasync_mount_points
    for mount in $reply; do
        [[ -r $mount/$_pc_datasync_hdd_file ]] || continue
        text=$(<$mount/$_pc_datasync_hdd_file)
        [[ $text =~ '"name": *"([^"]+)"' ]] || continue
        name=$match[1]
        names[$name]="mounted at $mount"
    done
    reply=()
    local REPLY
    _pc_datasync_dir
    local repo=$REPLY/repo
    if [[ -d $repo ]] && (( $+commands[git] )); then
        _pc_datasync_stamp $repo/refs/**/*(N.) $repo/packed-refs
        local stamp=$REPLY
        local cache_key="pc_datasync|hdds|$repo"
        local stamp_key="pc_datasync|hdds-stamp|$repo"
        if [[ ${_custom_completion_cache[$stamp_key]} != $stamp ]]; then
            local -a known=(${(u)${(M)${(f)"$(git --git-dir $repo log --all --format= --name-only -- scans/ 2>/dev/null)"}:#scans/hdd.*.tsv}})
            known=(${${known#scans/hdd.}%.tsv})
            _custom_completion_cache[$cache_key]=${(j: :)known}
            _custom_completion_cache[$stamp_key]=$stamp
        fi
        for name in ${=_custom_completion_cache[$cache_key]}; do
            (( $+names[$name] )) || names[$name]='known to the tracking repo'
        done
    fi
    for name in ${(ok)names}; do
        reply+=("hdd\\:$name:$names[$name]")
    done
}

# A location: local, a PC, hdd:<name>; the arguments: ref (the wow_addons checkout here), ref@
# (also ref@<pc>), nolocal (another PC only)
_pc_datasync_locations() {
    local -a reply specs=() pcs=()
    local flag
    (( ${@[(I)nolocal]} )) || specs+=('local:this PC'\''s own copy')
    _pc_datasync_pc_specs && pcs=($reply)
    specs+=($pcs)
    _pc_datasync_hdd_specs && specs+=($reply)
    if (( ${@[(I)ref*]} )); then
        specs+=('ref:the wow_addons checkout on this PC (read only)')
    fi
    if (( ${@[(I)ref@]} )); then
        local pc
        for pc in ${pcs%%:*}; do
            specs+=("ref@$pc:the wow_addons checkout on ${pc//\\:/:}")
        done
    fi
    _describe -t locations 'location' specs
}

# The first positional of diff / sync: the item, or (with --item given, or after it) a location;
# the argument: ref@ for diff
_pc_datasync_item_or_location() {
    if (( ${+opt_args[--item]} )); then
        _pc_datasync_locations "$@"
    else
        _pc_datasync_items
    fi
}

# This PC's jobs (jobs.json, a job's fields 3 spaces in): id, state, what
_pc_datasync_jobs() {
    (( ${+opt_args[--pc]} )) && { _message 'job id (another PC: its ids are not known here)'; return 1 }
    local REPLY
    _pc_datasync_dir
    local file=$REPLY/jobs.json line id= field
    [[ -r $file ]] || { _message 'job id (no jobs here)'; return 1 }
    local -a ids=() specs=()
    local -A state what
    for line in "${(@f)$(<$file)}"; do
        [[ $line =~ '^   "(id|state|what)": "([^"]*)"' ]] || continue
        field=$match[1]
        case $field in
            id) id=$match[2]; ids+=($id) ;;
            state) state[$id]=$match[2] ;;
            what) what[$id]=$match[2] ;;
        esac
    done
    for id in $ids; do
        specs+=("$id:${state[$id]}  ${what[$id]}")
    done
    _describe -t jobs 'job' specs
}

# The mount points `hdd name` can name
_pc_datasync_mounts() {
    local -a reply mounts
    _pc_datasync_mount_points
    mounts=(${reply//:/\\:})
    (( $#mounts )) && _describe -t mounts 'mount point' mounts || _files -/
}

# The proposed name of the HDD at the mount point given: its own, else its volume label as a name
_pc_datasync_proposed_name() {
    local mount=${(Q)words[CURRENT-1]} name= text
    if [[ -r $mount/$_pc_datasync_hdd_file ]]; then
        text=$(<$mount/$_pc_datasync_hdd_file)
        [[ $text =~ '"name": *"([^"]+)"' ]] && name=$match[1]
    fi
    if [[ -z $name ]] && (( $+commands[findmnt] )); then
        name=${${${(L)"$(findmnt -no LABEL -- $mount 2>/dev/null)"}//[^a-z0-9.]##/_}##_}
        name=${name%%_}
    fi
    if [[ -n $name ]]; then
        local -a specs=("$name:the proposed name")
        _describe -t names 'name' specs
    else
        _message 'name'
    fi
}

# The first word: the subcommands, else (none matches) status's items - status is the default
_pc_datasync_first() {
    local -a commands=(
        'status:every item at every location known, grouped and compared (the default)'
        'scan:scan this PC'\''s copies, the mounted HDDs and the wow_addons checkout (--pc: another PC)'
        'fetch:the other PCs'\'' tracking branches into refs/peers/* (their scans)'
        'diff:two copies of an item compared file by file'
        'sync:one item (or a file / dir of it) from one location to another'
        'trash:what the syncs moved to the trash (list, purge)'
        'hdd:the HDDs mounted here; hdd name <mount> [<name>] names one (--pc: on another PC)'
        'config:this PC'\''s settings; config <item> <dir> sets an item'\''s dir'
        'items:where each item is on this PC and the mounted HDDs'
        'log:an item'\''s history in the tracking repo'
        'repo:the tracking repo: path, size, commits, peers (repo gc packs it)'
        'jobs:the scans / syncs pc_remote ran here as jobs (--pc: another PC'\''s)'
        'peers:every PC on the tailnet and what its pc_remote answers'
        'check-config:test every connection string in config.txt / sqls_config.txt (here, --pc / --all elsewhere)'
        'env:the managed env vars (tokens, ntfy topics) across the PCs and the phone'\''s apps (status, push, phone)'
    )
    _describe -t commands 'command' commands && return 0
    _pc_datasync_items
}

_pc_datasync() {
    local curcontext=$curcontext state state_descr line ret=1
    typeset -A opt_args
    local -a common=(
        '(- *)'{-h,--help}'[the subcommand help]'
        '--show-cmd[print the equivalent shell commands instead of running anything]'
        '--cmd-shell=[the shell for --show-cmd]:shell:((bash\:"bash (the default here)" powershell\:PowerShell))'
        '(-y --yes)'{-y,--yes}'[answer yes to the confirmation (unattended runs)]'
        '(-v --verbose)'{-v,--verbose}'[also list what is skipped and why]'
        '(-q --quiet)'{-q,--quiet}'[no progress line while scanning]'
    )
    local item_opt='*--item=[an item (as the positional)]:item:_pc_datasync_items'
    _arguments -C $common $item_opt '(- *)--version[print the version]' \
        '1: :_pc_datasync_first' '*:: :->args' && ret=0
    [[ $state == args ]] || return ret
    curcontext=${curcontext%:*:*}:pc_datasync-$words[1]:
    case $words[1] in
        scan)
            _arguments $common $item_opt \
                '*--loc=[only this location (a PC or an HDD elsewhere: a job there)]:location:_pc_datasync_locations ref' \
                '--no-hdd[leave the HDDs out]' \
                '--no-ref[leave the wow_addons checkout out]' \
                '*--pc=[scan on another PC, then fetch its branch]:pc:_pc_datasync_pcs' \
                '*:item:_pc_datasync_items' && ret=0
            ;;
        fetch)
            _arguments $common $item_opt \
                '--rescan[ask every PC that answers to scan first]' \
                '*--pc=[only this PC]:pc:_pc_datasync_pcs' \
                '*:item:_pc_datasync_items' && ret=0
            ;;
        diff)
            _arguments $common $item_opt \
                '*--loc=[a location (as the positionals)]:location:_pc_datasync_locations ref@' \
                '--content[the text changes of the differing files]' \
                '(-n --limit)'{-n+,--limit=}'[files listed per kind (0 = all)]:count:((0\:all 20\:20 100\:100))' \
                '--with=[compare with another item]:item:_pc_datasync_items' \
                '--by-dir[counts per top-level dir]' \
                '--all[every file, and whole content diffs]' \
                '(-U --context)'{-U+,--context=}'[--content: lines of context]:lines:((3\:"3 (the default)" 10\:10 0\:none))' \
                '--secrets[--content: print keys, tokens and passwords as they are (default <hidden N>)]' \
                '--json[the comparisons as json, -n files per kind (what /datasync/diff answers the app)]' \
                '1:item or location:_pc_datasync_item_or_location ref@' \
                '2:location:_pc_datasync_locations ref@' \
                '3:location:_pc_datasync_locations ref@' && ret=0
            ;;
        sync)
            _arguments $common $item_opt \
                '--from=[the source: a PC (local: this one), hdd:<name>]:location:_pc_datasync_locations' \
                '--to=[the destination, the same way]:location:_pc_datasync_locations' \
                '--path=[only this file or subdir of the item]:path: ' \
                '--into=[collections: into this subdir at the destination (. = the top)]:subdir:((.\:"the top level"))' \
                '--replace[add / config: replace the differing files too (the old to the trash)]' \
                '--source-pc=[local-config HDD -> this PC: whose files]:pc:_pc_datasync_pcs' \
                '--in-place[wow-data: change only what differs, no staged copy]' \
                '(-n --dry-run)'{-n,--dry-run}'[print the plan only, write nothing]' \
                '--all[list every file of the plan]' \
                '1:item or location:_pc_datasync_item_or_location' \
                '2:from:_pc_datasync_locations' \
                '3:to:_pc_datasync_locations' && ret=0
            ;;
        trash)
            _arguments $common \
                '*--item=[only this item batches]:item:_pc_datasync_items' \
                '*--loc=[only this location]:location:_pc_datasync_locations' \
                '--older=[only batches older than this]:age:((30d\:"30 days" 2w\:"2 weeks" 12h\:"12 hours" 90m\:"90 minutes"))' \
                '--all[with -v: every file of a batch]' \
                '--pc=[another PC: its trash and its HDDs (a job there; purge asks here)]:pc:_pc_datasync_pcs' \
                '1:action or item:_pc_datasync_trash_first' \
                '*:item:_pc_datasync_items' && ret=0
            ;;
        hdd)
            _arguments $common \
                '--pc=[another PC: its mounted HDDs, or name one there (a job there)]:pc:_pc_datasync_pcs' \
                '--mount=[name: the drive or mount (as the positional)]:mount point:_pc_datasync_mounts' \
                '--name=[name: the HDD name (as the positional)]:name:' \
                '1:action:((name\:"name an HDD (writes <mount>/.pc_datasync/hdd.json)"))' \
                '2:mount point:_pc_datasync_mounts' \
                '3:name:_pc_datasync_proposed_name' && ret=0
            ;;
        config)
            _arguments $common \
                '--dir=[the dir (as the positional)]:dir:_files -/' \
                '--unset[forget the item dir on this PC]' \
                '1:item:_pc_datasync_items local-config' \
                '2:dir:_files -/' && ret=0
            ;;
        log)
            _arguments $common $item_opt \
                '*--loc=[only this location]:location:_pc_datasync_locations ref@' \
                '(-n --max-count)'{-n+,--max-count=}'[versions per location (0 = all)]:count:((0\:all 20\:20 100\:100))' \
                '(-p --paths)'{-p,--paths}'[list the changed paths]' \
                '--all-paths[with --paths: every changed path]' \
                '*:item:_pc_datasync_items' && ret=0
            ;;
        repo)
            _arguments $common '1:action:((gc\:"pack the tracking repo"))' && ret=0
            ;;
        jobs)
            _arguments $common \
                '--pc=[another PC jobs]:pc:_pc_datasync_pcs' \
                '(-n --lines)'{-n+,--lines=}'[with an id: the last lines of its output (0 = all kept)]:count:((0\:all 20\:20 100\:100))' \
                '1:job:_pc_datasync_jobs' && ret=0
            ;;
        peers)
            _arguments $common && ret=0
            ;;
        check-config)
            local only_names=_check_connections_names
            (( $+functions[_check_connections_names] )) || only_names=' '
            _arguments $common \
                '*--pc=[on another PC (a job there, its own files)]:pc:_pc_datasync_pcs' \
                '--all[this PC and every PC that answers]' \
                '--remote[also log in to servers that aren'\''t the PC itself]' \
                "*--only=[only entries whose name, database or file name matches (glob)]:entry:$only_names" \
                '(-p --problems)'{-p,--problems}'[this PC alone: only what isn'\''t ok]' \
                '--json[as json]' && ret=0
            ;;
        status)
            _arguments $common $item_opt \
                '--json[the status as json (what /datasync/status answers the app)]' \
                '*:item:_pc_datasync_items' && ret=0
            ;;
        env)
            _arguments $common \
                '*--name=[push: a name (as the positionals)]:name:_pc_datasync_env_names' \
                '*--pcs=[status: only these PCs (repeatable, or comma separated)]:pc:_pc_datasync_pcs' \
                '--phone[status / push: the phone'\''s apps too, through the PC it is plugged into]' \
                '--phone-pc=[the PC the phone is plugged into (default this PC)]:pc:_pc_datasync_pcs' \
                '--serial=[the phone'\''s adb serial (default the one phone connected)]:serial: ' \
                '--from=[push: the PC whose value is right]:pc:_pc_datasync_pcs' \
                '*--to=[push: the PCs to fix (repeatable, or comma separated), or all]:pc:_pc_datasync_env_targets' \
                '(-n --dry-run)'{-n,--dry-run}'[push: what would change on each target, nothing written]' \
                '--json[status / phone: as json (fingerprints, never values)]' \
                '1:action:_pc_datasync_env_first' \
                '*:name:_pc_datasync_env_push_names' && ret=0
            ;;
        *)
            # status, items, or an item first (status is the default)
            _arguments $common $item_opt '*:item:_pc_datasync_items' && ret=0
            ;;
    esac
    return ret
}

# trash's first word: list / purge, or an item
_pc_datasync_trash_first() {
    local -a actions=('list:the batches (the default)' 'purge:delete batches (asks first)')
    _describe -t actions 'action' actions
    _pc_datasync_items
}

# env's first word: status / push / phone
_pc_datasync_env_first() {
    local -a actions=('status:every name on every PC (the default)'
                      'push:a PC'\''s value to other PCs and the phone (asks first)'
                      'phone:the phone plugged in here: its apps against this PC')
    _describe -t actions 'action' actions
}

# The managed env var names: datasync/envvars.py's VARS lines (Var("NAME", ...), or a *_NAME
# constant of the file), names only, cached until the file changes
_pc_datasync_env_names() {
    local REPLY root file line name rest what
    _pc_datasync_root || { _message 'env var (no pc_datasync dir found)'; return 1 }
    root=$REPLY
    file=$root/datasync/envvars.py
    [[ -r $file ]] || return 1
    _pc_datasync_stamp $file
    local stamp=$REPLY
    local cache_key="pc_datasync|envnames|$file"
    local stamp_key="pc_datasync|envnames-stamp|$file"
    if [[ ${_custom_completion_cache[$stamp_key]} != $stamp ]]; then
        local -A constants
        local -a specs=()
        for line in "${(@f)$(<$file)}"; do
            if [[ $line =~ '^([A-Z_]+_NAME) = "([^"]+)"' ]]; then
                constants[$match[1]]=$match[2]
            elif [[ $line =~ '^[[:space:]]+Var\(("([^"]+)"|([A-Z_]+))(.*)$' ]]; then
                name=${match[2]:-${constants[$match[3]]}}
                rest=$match[4]
                [[ -n $name ]] || continue
                what='PCs only'
                [[ $rest == *phone=True* ]] && what='PCs and the phone'\''s apps'
                [[ $rest == *RESTART_PC_REMOTE* ]] && what+=', pc_remote restarts'
                [[ $rest == *derive=* ]] && what+=', derived when unset'
                specs+=("$name:$what")
            fi
        done
        _custom_completion_cache[$cache_key]=${(pj:\n:)specs}
        _custom_completion_cache[$stamp_key]=$stamp
    fi
    local -a names=("${(@f)_custom_completion_cache[$cache_key]}")
    _describe -t names 'env var' names
}

# env's later words: the names, after push only
_pc_datasync_env_push_names() {
    [[ $words[2] == push ]] && _pc_datasync_env_names
}

# --to: all, or a PC
_pc_datasync_env_targets() {
    local -a all=('all:every PC that answers')
    _describe -t all 'all' all
    _pc_datasync_pcs
}

# python3 .../pc_datasync.py: only that script (the other scripts of scripts/bg keep python's own)
_pc_datasync_launch() {
    local REPLY
    _pc_datasync_root
    _runner_python_named ${REPLY:-$PWD} _pc_datasync $_pc_datasync_script
}

custom_completion_register _pc_datasync pc_datasync.py pc_datasync
custom_completion_launcher _pc_datasync_launch python python3 py
