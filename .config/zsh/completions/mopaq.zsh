# mopaq ({code_root_dir}/dev/wow/mpq, Gophercraft's Go MPQ library): its cobra tool cmd/mopaq, as
# the exe and with go run in the checkout. pflag style: -o dir, -odir, --export-directory=dir.
#
#   mopaq <Tab>                      block, export, info, list, read, completion, help
#   mopaq info --<Tab>               the table dumps
#   mopaq list -a <Tab>              the hash algorithms of cmd/list.go
#   go run ./cmd/mopaq export -<Tab> -d / -o
#
# export, list and read take -d / --data-directory (add_set_commands in cmd/open.go).

typeset -g _mopaq_markers='cmd/mopaq/main.go cmd/mopaq/cmd/root.go'

# reply = the keys of hash_functions in cmd/list.go
_mopaq_hashes_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ '^[[:space:]]*"([a-z0-9]+)":[[:space:]]*[a-z0-9]+\.New' ]] && reply+=($match[1])
    done
}

_mopaq_hashes() {
    local REPLY
    custom_completion_root dev/wow/mpq ${=_mopaq_markers} || { _values 'hash' md5 sha1 sha256 sha512; return }
    local file=$REPLY/cmd/mopaq/cmd/list.go
    local -a reply
    custom_completion_cached "mopaq hashes $file" $file -- _mopaq_hashes_read $file
    _describe -t hashes 'hash algorithm (empty: no hashing)' reply
}

_mopaq_archives() {
    _files -g '*.(mpq|MPQ|json)(-.)'
}

_mopaq() {
    local -a help=('(- *)'{-h,--help}'[help for the command]')
    if (( CURRENT == 2 )) && [[ $PREFIX == -* ]]; then
        _arguments $help
        return
    elif (( CURRENT == 2 )); then
        local -a commands=(
            'block:dump the indexed file block to stdout'
            'export:export an MPQ set (archives or a chain json) to a directory'
            'info:read info about an MPQ archive'
            'list:list an MPQ set (archives or a chain json)'
            'read:copy a file of the set to stdout'
            'completion:the completion script of a shell'
            'help:help about a command'
        )
        _describe -t commands 'command' commands
        return
    fi
    local command=$words[2]
    shift words
    (( CURRENT-- ))
    case $command in
        block) _arguments $help '1:mpq file:_mopaq_archives' '2:block index:' ;;
        export)
            _arguments -s $help \
                '(-o --export-directory)'{-o+,--export-directory=}'[the output directory]:dir:_files -/' \
                '(-d --data-directory)'{-d+,--data-directory=}'[the Data directory of a chain json]:dir:_files -/' \
                '*:mpq files or chain json:_mopaq_archives' ;;
        info)
            _arguments $help \
                '--hash-table[all of the hash table]' \
                '--block-table[all of the block table]' \
                '--het-table[all of the HET table (extended hash table)]' \
                '--bet-table[all of the BET table (extended block table)]' \
                '1:mpq file:_mopaq_archives' ;;
        list)
            _arguments -s $help \
                '(-a --hash-algorithm)'{-a+,--hash-algorithm=}'[hash every file]:hash:_mopaq_hashes' \
                '(-d --data-directory)'{-d+,--data-directory=}'[the Data directory of a chain json]:dir:_files -/' \
                '*:mpq files or chain json:_mopaq_archives' ;;
        read)
            _arguments -s $help \
                '(-d --data-directory)'{-d+,--data-directory=}'[the Data directory of a chain json]:dir:_files -/' \
                '*:mpq files or chain json, then the archived file:_mopaq_archives'
            ;;
        completion)
            _arguments $help '--no-descriptions[no descriptions]' '1:shell:(bash fish powershell zsh)' ;;
        help) _arguments '1:command:(block export info list read completion)' ;;
        *) _arguments $help ;;
    esac
}
custom_completion_register _mopaq mopaq

_mopaq_launch() {
    local REPLY word
    custom_completion_root -m dev/wow/mpq ${=_mopaq_markers} || return 1
    # go run ./cmd/mopaq, or go run . in cmd/mopaq
    for word in ${words[3,CURRENT-1]}; do
        [[ $word == -* ]] && continue
        [[ $word == *mopaq* || ( $word == . && $PWD == */cmd/mopaq ) ]] || return 1
        break
    done
    _runner_go $REPLY _mopaq
}
custom_completion_launcher _mopaq_launch go
