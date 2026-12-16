# The tree-sitter tools of {code_root_dir}/dev/x/utils/treesitter, mostly TypeScript: run through npm,
# npx ts-node or the compiled dist/*.js.
#
#   code-translate-web      npm run compile:cs -- --file <Tab>     the .cs files of the project
#                           npm run skeletons -- --variant <Tab>   analyze, gen-filled too
#   api-surface-checker     npm run check -- --group <Tab> --lang go,<Tab>
#   code-xref-web           npx ts-node src/cli.ts <dir> --<Tab>; its server and csharp-analyzer-web's
#                           take a start dir (npm start -- <Tab>)
#   find-all-custom-types   npx ts-node analyze-csharp.ts --<Tab>, clean-analyze-csharp-output.sh
#   find-custom-types, gen-skeleton (gen-skeleton.ts, gen-skeleton_cs.ts)
#   TreeCodeGen             dotnet run -- --<Tab>, cleanup.sh
#   scripts/validate_skeletons, the clean scripts
#
# The projects, groups, languages and variants are read from the tools' own tables (src/config.ts).

# _utils_ts_table_read <NAME> <file>: reply = the keys of a table of a .ts file, NAME = { key: {...} }
# or NAME = [ { id: "key", name: "text" } ]. The description is the name, or the csDir of a project
# (envPath("dev", "x") -> dev/x)
_utils_ts_table_read() {
    local line key match mbegin mend
    local -i inside=0
    reply=()
    for line in "${(@f)$(<$2)}"; do
        if (( ! inside )); then
            [[ $line == *"const $1"[:\ ]*[\{\[] ]] && inside=1
        elif [[ $line == [\}\]]* ]]; then
            break
        elif [[ $line =~ '^  "?([A-Za-z0-9_-]+)"?: *\{' ]]; then
            reply+=("$match[1]")
        elif [[ $line =~ '^  \{ id: "([^"]+)", *name: "([^"]+)"' ]]; then
            reply+=("$match[1]:$match[2]")
        elif [[ $line =~ '^    csDir: envPath\((.*)\)' ]]; then
            reply[-1]+=":${${match[1]//\"/}//, //}"
        elif [[ $line =~ '^    name: "([^"]+)"' ]]; then
            reply[-1]+=":$match[1]"
        fi
    done
}

# _utils_ts_table <NAME> <file under the tool's dir>: reply = the entries; tool = the dir the line is in
_utils_ts_table() {
    local file=$tool/$2
    reply=()
    [[ -r $file ]] || return 1
    custom_completion_cached "ts table $1 $file" $file -- _utils_ts_table_read $1 $file
}

_utils_ts_values() {
    local -a reply entries
    _utils_ts_table $2 $3 || return 1
    entries=($reply)
    [[ -n $4 ]] && entries+=("$4")
    _describe -V -t values $1 entries
}

_utils_ts_comma_values() {
    local -a reply
    _utils_ts_table $2 $3 || return 1
    local -a entries=($reply)
    _runner_comma_list values $1 ${entries:#*:*}: ${(M)entries:#*:*} "all:every one (the default)"
}

# --- code-translate-web --------------------------------------------------------------------------

# the .cs files of the project given (--project, default wc_clean_new_cs), by their name
_utils_translate_files_read() {
    reply=($1/**/*.cs(N.))
    reply=(${(u)${reply:#*/(bin|obj)/*}:t})
}

_utils_translate_files() {
    local -a reply
    local project=${(v)opt_args[(I)--project]:-wc_clean_new_cs} dir
    _utils_ts_table PROJECTS src/config.ts || return 1
    dir=${code_root_dir%/}/${${(M)reply:#${project}:*}#*:}
    [[ -d $dir ]] || return 1
    custom_completion_cached "translate files $dir" $dir $dir/*(N/) -- _utils_translate_files_read $dir
    _wanted files expl '.cs file' compadd -- $reply
}

typeset -ga _utils_translate_common=(
    '--project[the project]:project: _utils_ts_values project PROJECTS src/config.ts'
    '--verbose[log more]'
)

_utils_translate_analyze() {
    _arguments $_utils_translate_common \
        '--refresh[build the dependency cache again]' \
        '--deps[print the dependencies and bodies of this file]:file:_utils_translate_files' \
        '1:project: _utils_ts_values project PROJECTS src/config.ts'
}

_utils_translate_skeletons() {
    _arguments $_utils_translate_common \
        '--variant[the variants, comma separated]:variant: _utils_ts_comma_values variant VARIANTS src/cli/gen-skeletons.ts' \
        '--out[the output dir (default skeleton_output/<project>)]:dir:_files -/' \
        '--no-skip-short[strip the short bodies (up to 3 lines) too]' \
        '1:project: _utils_ts_values project PROJECTS src/config.ts'
}

_utils_translate_filled() {
    _arguments $_utils_translate_common \
        '--force[write the files that exist again]' \
        '--out[the output dir]:dir:_files -/' \
        '1:project: _utils_ts_values project PROJECTS src/config.ts'
}

_utils_translate_compile() {
    _arguments $_utils_translate_common \
        '--mode[what is compiled (default both)]:mode:((skeleton\:"the skeletons" bodies\:"one body at a time" both\:"skeletons and bodies" all\:"the whole project together"))' \
        '--file[only this file, by name or relative path]:file:_utils_translate_files' \
        '--body[only this body: its name (every overload) or index]:body:' \
        '--deps[the dependencies compiled with it (default source)]:deps:((source\:"the original source, stubbed" filled\:"the filled_no_stubs files"))' \
        '(--transitive)--no-transitive[the direct dependencies only]' \
        '(--no-transitive)--transitive[their dependencies too (the default of --deps source)]' \
        '--framework[the target framework (default net8.0)]:framework:(net8.0 net9.0 net10.0)' \
        '--max[at most this many files (default 0, all)]:files:(0 1 10)' \
        '--max-bodies[at most this many bodies (default 0, all)]:bodies:(0 1 10)' \
        '--dry[print what would be compiled]' \
        '--defines[the preprocessor defines per file]:json:_files -g "*.json"' \
        '--fix-prompts[write a prompt for every failed case]' \
        '--filler[stub the bodies with the SkeletonFiller exe]' \
        '--filler-exe[that exe or .dll (default\: found by itself)]:exe:_files' \
        '--filler-mode[its mode (default roslyn)]:mode:(roslyn regex manual)' \
        '--no-clean[keep the build dirs]'
}

# npm's script names, or the .ts file run with ts-node
_utils_translate_app() {
    local tool=${words[1]%%/code-translate-web/*}/code-translate-web
    case ${_runner_npm_script:-${words[1]:t:r}} in
        analyze) _utils_translate_analyze ;;
        skeletons|gen-skeletons) _utils_translate_skeletons ;;
        gen-filled) _utils_translate_filled ;;
        compile:cs|compile-test) _utils_translate_compile ;;
        *) _message 'no arguments' ;;
    esac
}

# --- api-surface-checker -------------------------------------------------------------------------

_utils_surface_app() {
    local tool=${words[1]%%/api-surface-checker/*}/api-surface-checker
    [[ ${_runner_npm_script:-check} == check ]] || { _message 'no arguments'; return }
    _arguments \
        '(1)--group[the API surfaces, comma separated]:group: _utils_ts_comma_values group GROUPS src/config.ts' \
        '--lang[the languages, comma separated]:language: _utils_ts_comma_values language TARGET_LANGS src/config.ts' \
        '--prompts[write fix prompts for what is missing]' \
        '--split[one prompt per missing symbol (implies --prompts)]' \
        '(--no-extras)--extras[list what the C# side does not have too]' \
        '(--extras)--no-extras[without those]' \
        '--dump[list every symbol found, compare nothing]' \
        '--json[write the report as json]:file:_files -g "*.json"' \
        '--verbose[log more]' \
        '(--group)1:group: _utils_ts_comma_values group GROUPS src/config.ts'
}

# --- code-xref-web, csharp-analyzer-web ----------------------------------------------------------

_utils_xref_cli() {
    _arguments \
        '(--no-skeletons)--skeletons[write the skeleton files]' \
        '(--skeletons)--no-skeletons[do not (the default)]' \
        '(--no-comments)--comments[keep the comments in the skeletons]' \
        '(--comments)--no-comments[remove them (the default)]' \
        '(--no-metadata)--metadata[write the metadata of the skeletons]' \
        '(--metadata)--no-metadata[do not (the default)]' \
        '--metadata-mode=-[where the metadata goes]:mode:((sidecar\:"a .skeleton.meta.json (the default)" inline\:"at the top of the skeleton" both\:"both"))' \
        '--bodies[look for usages inside the bodies too]' \
        '(--no-imports)--imports[write an .imports.txt per skeleton (the default)]' \
        '(--imports)--no-imports[do not]' \
        '(--no-reports)--reports[write the text reports (the default)]' \
        '(--reports)--no-reports[do not]' \
        '--skip-short-methods[keep the bodies of up to 3 lines]' \
        '--output=-[the output root (default the cwd)]:dir:_files -/' \
        '*--extra=-[one more dir to include]:dir:_files -/' \
        '--json[print the result as json]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:dir or file:_files'
}

# the web servers: the dir the page starts with
_utils_xref_server() {
    case ${_runner_npm_script:-start} in
        start*|wc) _arguments '1:start dir (default wc_clean_new_cs):_files -/' ;;
        *) _message 'no arguments' ;;
    esac
}

# --- the single scripts --------------------------------------------------------------------------

_utils_analyze_csharp() {
    _arguments \
        '(--no-comments)--keep-comments[keep the comment lines in the skeletons]' \
        '(--keep-comments)--no-comments[strip them (the default)]' \
        '(--no-meta)--meta[write the skeleton metadata]' \
        '(--no-meta --meta-sidecar)--meta-inline[... in the skeleton file]' \
        '(--no-meta --meta-inline)--meta-sidecar[... as a .meta.json file (the default place)]' \
        '(--meta --meta-inline --meta-sidecar)--no-meta[no metadata (the default)]' \
        '(--no-skip-short)--skip-short[keep the bodies of up to 3 lines (the default)]' \
        '(--skip-short)--no-skip-short[replace every body]' \
        '--analyze-bodies[look for types inside the bodies too]' \
        '--no-write[write the reports and charts only]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:dir or file (default wc_clean_new_cs):_files'
}

_utils_find_custom_types() {
    _arguments '1:C# file:_files -g "*.cs"'
}

_utils_gen_skeleton() {
    _arguments \
        '--single-file[every skeleton in one file]' \
        '--keep-comments[keep the comment lines (default\: removed)]' \
        '--metadata[write the replacement metadata, at the top of the file]' \
        '--metadata-separate[... as a .meta.json file]' \
        '--absolute-paths[absolute paths in the headers of --single-file]' \
        '--skip-short-methods[keep the bodies of up to 3 lines]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:dir or file (default wc_clean_new_cs):_files'
}

_utils_treecodegen() {
    _arguments \
        '(-v --verbose)'{-v,--verbose}'[log more]' \
        '--dry-run[ask the AI, write no prompts]' \
        '--skip-existing[skip the files that have a prompt]' \
        '--no-cache[ask the AI again, whatever is in the cache]'
}

_utils_treecodegen_cleanup() {
    _arguments '(-n --dry-run)'{-n,--dry-run}'[print what would be removed]' '(- *)'{-h,--help}'[print the help]'
}

_utils_translate_clean() {
    _arguments '1:scope:((--all\:"dist and node_modules too"))'
}

_utils_clean_analyze_output() {
    _arguments '1:project dir (default wc_clean_new_cs):_files -/'
}

# the dirs with .meta.json files: skeleton_output_dir/<variant>/<script>
_utils_validate_metadata() {
    local -a dirs=(${words[1]:h}/skeleton_output_dir/*metadata*/*(N/))
    dirs=(${dirs#$PWD/})
    _arguments \
        '(-v --verbose)'{-v,--verbose}'[print the details]' \
        '1:metadata dir:{ (( $#dirs )) && compadd -f -- $dirs; _files -/ }'
}

_utils_treesitter_launch() {
    _gfx_projects_launch \
        'npm|package.json|/treesitter/code-translate-web|_utils_translate_app' \
        'npm|package.json|/treesitter/api-surface-checker|_utils_surface_app' \
        'npm|package.json|/treesitter/code-xref-web|_utils_xref_server' \
        'npm|package.json|/treesitter/csharp-analyzer-web|_utils_xref_server' \
        'dotnet|TreeCodeGen.csproj|/TreeCodeGen/TreeCodeGen|_utils_treecodegen'
}

custom_completion_launcher _utils_treesitter_launch npm dotnet
custom_completion_register _utils_treecodegen TreeCodeGen
custom_completion_script _utils_translate_app \
    code-translate-web/{src/cli,dist/cli}/{analyze,gen-skeletons,gen-filled,compile-test}.{ts,js}
custom_completion_script _utils_surface_app api-surface-checker/{cli/check.ts,dist/cli/check.js}
custom_completion_script _utils_xref_cli code-xref-web/{src/cli.ts,dist/cli.js}
custom_completion_script _utils_xref_server {code-xref-web,csharp-analyzer-web}/{src/server.ts,dist/server.js}
custom_completion_script _utils_analyze_csharp find-all-custom-types/analyze-csharp.ts
custom_completion_script _utils_find_custom_types find-custom-types/find-custom-types.ts
custom_completion_script _utils_gen_skeleton gen-skeleton/{gen-skeleton,gen-skeleton_cs}.ts
custom_completion_script _utils_treecodegen_cleanup treesitter/TreeCodeGen/cleanup.sh
custom_completion_script _utils_translate_clean code-translate-web/clean.sh
custom_completion_script _utils_clean_analyze_output find-all-custom-types/clean-analyze-csharp-output.sh
custom_completion_script _utils_validate_metadata validate_skeletons/validate_skeleton_metadata.py
custom_completion_script _py_argparse \
    validate_skeletons/test_skeleton_cross_validation.py code-translate-web/cleanup_jks_from_skeleton_output.py
