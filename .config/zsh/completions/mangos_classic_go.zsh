# mangos-classic-go ({code_root_dir}/dev/go/mangos-classic-go), the Go port of CMaNGOS Classic: go
# build / run in the checkout and the exes in bin/. The programs' own args are in _cmangos.zsh.
#
#   go build -tags <Tab> -o bin/ ./cmd/...     the build tags of internal/buildopt (the CMake options)
#   go build <Tab>                             ./cmd/... and the programs in cmd/
#   go run ./cmd/ad -<Tab>                     that program's args
#   ./bin/mangosd -c <Tab>

# reply = `<tag>:<what it mirrors>` per tag of internal/buildopt ($1). An option's pair of files has
# the tag in its //go:build line, negated in the file without it. refused.go holds the tags that stop
# the build
_mangos_classic_go_tags_read() {
    local file text about match mbegin mend
    reply=()
    for file in $1/*.go; do
        [[ ${file:t} == refused.go ]] && continue
        text=$(<$file)
        [[ $text =~ '//go:build ([a-z0-9_]+)' ]] || continue
        local tag=$match[1]
        [[ $text =~ 'mirrors the ([^,.]*)' ]] && about=$match[1] || about=
        [[ $tag == no_* ]] && about="turns off the $about"
        reply+=("$tag:$about")
    done
}

_mangos_classic_go_tags() {
    local -a reply
    local dir=$_runner_root/internal/buildopt
    custom_completion_cached "mangos-classic-go tags $dir" $dir $dir/*.go(N) -- \
        _mangos_classic_go_tags_read $dir
    _runner_comma_list tags 'build tag' $reply
}

# go run's program: the package word
_mangos_classic_go_app() {
    case $_mangos_classic_go_package in
        *cmd/mangosd) _cmangos_mangosd ;;
        *cmd/realmd) _cmangos_realmd ;;
        *cmd/ad) _cmangos_ad ;;
        *cmd/vmap_extractor) _cmangos_vmap_extractor ;;
        *cmd/vmap_assembler) _cmangos_vmap_assembler ;;
        *cmd/MoveMapGen) _cmangos_movemapgen ;;
        *) _files ;;
    esac
}

_mangos_classic_go_launch() {
    local REPLY _mangos_classic_go_package
    custom_completion_project _cmangos_projects && [[ $custom_completion_found == dev/go/* ]] || return 1
    _mangos_classic_go_package=${${words[(r)(./|)cmd/*]}%/}
    local -a programs=($REPLY/cmd/*(N/:t))
    _runner_go $REPLY _mangos_classic_go_app _mangos_classic_go_tags ./cmd/{...,${^programs}}
}
custom_completion_launcher _mangos_classic_go_launch go
