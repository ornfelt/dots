# nvcs ({code_root_dir}/dev/cs/my_cs/nvcs), the Neovim-like editor in C#: its exe and nvcs.sh, which
# builds it when needed. The options mirror src/nvcs/Cli.cs.
#
#   nvcs <Tab>                      the files here
#   dotnet run --project src/nvcs -- --<Tab>    the same options

_nvcs() {
    if [[ $PREFIX == +* ]]; then
        _message 'line number (+ alone: the last line) or command'
        return
    fi
    _arguments \
        '(--clean)-u[use this config file]:config:_nvcs_configs' \
        '(-u)--clean[no config (-u NONE)]' \
        '*'{-c,--cmd}'[run a command after loading the first file]:command:' \
        '--headless[no UI]' \
        '(-V --verbose)'{-V,--verbose}'[verbose log]' \
        '(- *)'{-v,--version}'[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:file:_files'
}

_nvcs_configs() {
    _wanted configs expl 'config' compadd -- NONE
    _files
}

custom_completion_script _nvcs my_scripts/2025/nvcs.sh
custom_completion_register _nvcs nvcs

_nvcs_launch() { _gfx_projects_launch 'dotnet|nvcs.csproj|/nvcs/src/nvcs|_nvcs' }
custom_completion_launcher _nvcs_launch dotnet
