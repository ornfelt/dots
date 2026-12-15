# Scripts on files and dirs: dump_files.sh (.dump_files), clean.sh (.clean), proj_summarize.sh
# (.proj_summarize), git_ignore.sh (.git_ignore), lsh.sh (.lsh), the space_*.sh, and find_files.sh
# (.find_files) and dir_sizes.sh (.dir_sizes) in {my_notes_path}/scripts/files. Without an alias:
# compress.sh, extract.sh, copy_path.sh, diff_recordings.sh, gen_merm.sh and gen_plant.sh.
#
#   clean.sh <Tab>                  the languages
#   dump_files.sh . --extensions <Tab>

_code_languages() {
    local -a languages=(
        'c:C' 'cs:C# (csharp)' 'cpp:C++ (c++)' 'go:Go (golang)' 'java:Java' 'js:JavaScript'
        'ts:TypeScript' 'py:Python' 'rust:Rust (rs)'
    )
    _describe -V -t languages 'language' languages
}

_dump_files() {
    local booleans='((true\:yes false\:"no (the default)"))'
    local extensions='(.c .cpp .cs .go .h .hpp .java .js .lua .md .ps1 .py .rs .sh .ts .zsh)'
    _arguments \
        "--input-dir[the dir to dump, as the first arg]:dir:_files -/" \
        "--output-file[the output file, as the second arg]:output:_files" \
        "--recursive[sub dirs too, as the third arg]:recursive:$booleans" \
        "(--full-paths --use-full-paths)"{--full-paths,--use-full-paths}"[full paths in the headers]:full paths:$booleans" \
        "--extensions[only these extensions (quoted\: \".c .h\")]:extensions:$extensions" \
        "--exclude-dirs[not these dirs (quoted)]:dirs:(bin obj build node_modules target)" \
        '--include-patterns[only file names like these (quoted)]:patterns:' \
        '--exclude-patterns[not file names like these (quoted)]:patterns:(\*.g.cs \*.Designer.cs)' \
        '--metadata-header[a header about the dump]' \
        '(--debug-command --show-cmd)'{--debug-command,--show-cmd}'[print the command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:input dir:_files -/' \
        '2:output file (default dumped_files.txt):_files' \
        "3:recursive:$booleans" \
        "4:full paths:$booleans" \
        "5:extensions:$extensions" \
        '6:dirs to skip:(bin obj build node_modules target)'
}

_clean() {
    _arguments \
        '(-g --git-root)'{-p,--path}'[clean this dir]:dir:_files -/' \
        '(-n --no-recurse)'{-n,--no-recurse}'[not the sub dirs]' \
        '(-p --path)'{-g,--git-root}'[clean the root of the git repo]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:language:_code_languages'
}

# The args after the language go to that language's own script: a dir, and for some a filter / --deps
_proj_summarize() {
    local -a specs=()
    case ${(L)words[2]} in
        cpp|c++|java|js|javascript) specs=('(-f --filter)'{-f,--filter}'[only names with this text]:filter:') ;;
        go|golang) specs=('(-d --deps)'{-d,--deps}'[the dependencies too]') ;;
    esac
    _arguments $specs '1:language:_code_languages' '2:dir (default .):_files -/'
}

_git_ignore() {
    _arguments '1:language:_code_languages'
}

_lsh() {
    local -a modes=(
        'detail:ls -lh (the default)' 'dir:the dir itself (-d)' 'all:hidden files too (-A)'
        'size:the largest first (-S)' 'time:the newest first (-t)' 'type:with type marks (-F)'
        'inode:the inode numbers (-i)' 'perm:the permissions of the target (-d)'
        'recur:the sub dirs too (-R)' 'raw:your own ls flags after --'
    )
    local -i at=${words[(I)--]}
    if (( at && at < CURRENT )); then
        words=(ls "${(@)words[at+1,-1]}")
        (( CURRENT -= at - 1 ))
        _normal
        return
    fi
    if [[ $PREFIX == -* ]]; then
        _arguments '--debug[print the ls command only]' '(- *)--help[print the help]' '*:path:_files'
        return
    fi
    (( CURRENT == 2 )) && _describe -V -t modes 'mode' modes
    _files
}

_space_disks() {
    _arguments '(-c --show-cmd)'{-c,--show-cmd}'[print the commands only]' '(- *)'{-h,--help}'[print the help]'
}

_space_dirs() {
    local -a root=() target=('*:dir:_files -/')
    [[ ${words[1]:t} != space_repos.sh ]] && root=('(-r --root)'{-r,--root}'[the root dir / too]')
    [[ ${words[1]:t} == space_repos.sh ]] && target=('*:category or dir: _git_check_targets')
    _arguments $root \
        '(-n --top)'{-n,--top}'[how many dirs]:count:(10 20 50 100)' \
        '(-a --nested)'{-a,--nested}'[dirs inside listed dirs too]' \
        '(-c --show-cmd)'{-c,--show-cmd}'[print the commands only]' \
        '*'{-p,--path}'[a dir, as the positional]:dir:_files -/' \
        '(- *)'{-h,--help}'[print the help]' \
        $target
}

_find_files() {
    _arguments \
        '(-f --full-path)'{-f,--full-path}'[absolute paths]' \
        '(-n --no-recurse)'{-n,--no-recurse}'[this dir only]' \
        '(-c --contains)'{-c,--contains}'[match anywhere in the name]' \
        '(-s --case-sensitive)'{-s,--case-sensitive}'[case sensitive]' \
        '(-r --regex)'{-r,--regex}'[a regex on the relative path]' \
        '(-xd --exclude-dir)'{-xd,--exclude-dir}'[not these dirs, comma separated]:dirs:_sequence compadd - .git bin build node_modules obj target' \
        '(-xf --exclude-file)'{-xf,--exclude-file}'[not these files, comma separated]:files:_sequence _files' \
        '(-xe --exclude-ext)'{-xe,--exclude-ext}'[not these extensions, comma separated]:extensions:_sequence compadd - .dll .pdb .g.cs .Designer.cs' \
        '(-t --item-type)'{-t,--item-type}'[what to find]:type:((file\:"files (the default)" dir\:dirs all\:both))' \
        '(-o --out-file)'{-o,--out-file}'[write the list to a file]:output:_files' \
        '(-p --print-cmd)'{-p,--print-cmd}'[print the find command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:extension or pattern, comma separated:_sequence compadd - .c .cpp .cs .go .h .java .js .json .lua .md .ps1 .py .rs .sh .ts .txt .zsh' \
        '2:dir:_files -/'
}

_dir_sizes() {
    _arguments \
        '(-g --pattern)'{-g,--pattern}'[only names with this text]:pattern:' \
        '(-t --top)'{-t,--top}'[how many (0 = all, default 15)]:count:(0 10 15 30 50)' \
        '(-b --sort-by)'{-b,--sort-by}'[the sort column]:column:(size files dirs name)' \
        '(-a --ascending)'{-a,--ascending}'[the smallest first]' \
        '(-F --files-only -D --dirs-only)'{-F,--files-only}'[files only]' \
        '(-F --files-only -D --dirs-only)'{-D,--dirs-only}'[dirs only]' \
        '(-r --recursive)'{-r,--recursive}'[sub dirs too]' \
        '(-f --full-path)'{-f,--full-path}'[absolute paths]' \
        '(-s --case-sensitive)'{-s,--case-sensitive}'[the pattern is case sensitive]' \
        '(-o --out-file)'{-o,--out-file}'[write the list to a file]:output:_files' \
        '(-C --conversions)'{-C,--conversions}'[print the size unit formulas]' \
        '(-p --print-cmd)'{-p,--print-cmd}'[print the command only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:dir:_files -/' \
        '2:unit:(auto bytes kb mb gb tb)'
}

_compress_path() {
    local -a formats=(
        'zip:ZIP (the default)' 'tar:TAR, not compressed' 'tar.gz:TAR + gzip (tgz)'
        'tar.bz2:TAR + bzip2 (tbz2)' 'tar.xz:TAR + xz (txz)' 'tar.zst:TAR + zstd (tzst)'
        'tar.lz:TAR + lzip (tlz)' 'tar.lzma:TAR + LZMA' '7z:7-Zip' 'rar:RAR'
    )
    local -a single=('gz:gzip' 'bz2:bzip2' 'xz:xz' 'zst:zstd' 'lz:lzip' 'lzma:LZMA')
    if (( CURRENT == 2 )); then
        _files
    elif (( CURRENT == 3 )); then
        _describe -V -t formats 'format' formats
        # these take a file, not a dir
        [[ -d ${${(Q)words[2]}/#\~/$HOME} ]] || _describe -V -t single 'format for one file' single
    fi
}

_extract_archive() {
    _arguments '1:archive:_files -g "*.(#i)(tar|tar.*|tgz|tbz|tbz2|txz|tzst|tlz|zip|cbz|7z|rar|cbr|gz|bz2|xz|zst|lz|lzma)(-.)"'
}

# A path, or one with a placeholder that the script replaces: {my_notes_path}/<Tab>
_copy_path_arg() {
    local name
    for name in my_notes_path code_root_dir; do
        if compset -P "(\\\\|){$name(\\\\|)}/"; then
            _files -W ${(P)name}
            return
        fi
    done
    _files
    _wanted placeholders expl 'placeholder' compadd -S / -- '{my_notes_path}' '{code_root_dir}'
}

_copy_path() {
    _arguments \
        '1:path, or several comma separated:_copy_path_arg' \
        '2:any argument:((1\:"keep the path as typed, no placeholders"))'
}

# The flags count only after both dirs
_diff_recordings() {
    if (( CURRENT > 3 )); then
        _arguments '--no-duration[compare the sizes only]' '--verbose[more details]' '1: :' '2: :'
    else
        _arguments '1:first dir:_files -/' '2:second dir:_files -/'
    fi
}

# _diagram_input <glob> <description of all>
_diagram_input() {
    local -a all=("all:$2")
    _describe -t all 'all files' all
    _files -g $1
}

_gen_mermaid() {
    _arguments '1:input: _diagram_input "*.(md|mermaid)(-.)" "every .md and .mermaid file here"'
}

_gen_plantuml() {
    _arguments '1:input: _diagram_input "*.(txt|puml)(-.)" "every .txt and .puml file here"'
}

custom_completion_script _dump_files my_scripts/2025/dump_files.sh
custom_completion_script _clean my_scripts/2025/clean.sh
custom_completion_script _proj_summarize my_scripts/2025/proj_summarize.sh
custom_completion_script _git_ignore my_scripts/git_ignore.sh
custom_completion_script _lsh my_scripts/2025/lsh.sh
custom_completion_script _space_disks my_scripts/2025/space_disks.sh
custom_completion_script _space_dirs my_scripts/2025/space_repos.sh my_scripts/2025/space_home.sh \
    my_scripts/2025/space_all.sh
custom_completion_script _compress_path my_scripts/2025/compress.sh
custom_completion_script _extract_archive my_scripts/2025/extract.sh
custom_completion_script _copy_path my_scripts/copy_path.sh
custom_completion_script _diff_recordings my_scripts/2025/diff_recordings.sh
custom_completion_script _gen_mermaid my_scripts/gen_merm.sh
custom_completion_script _gen_plantuml my_scripts/gen_plant.sh
custom_completion_script _find_files scripts/files/find_files.sh
custom_completion_script _dir_sizes scripts/files/dir_sizes.sh
