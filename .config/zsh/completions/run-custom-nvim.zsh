# run-custom-nvim.sh: builds and starts my nvim fork ({code_root_dir}/dev/c/neovim, its master).
# The .ps1 twin completes run-custom-nvim.ps1, which installs the fork too; the options are the
# same ones. The options mirror the script's case; they are matched case-insensitively.
#
#   ./run-custom-nvim.sh <Tab>         files for nvim (or, first, the neovim checkout to build)
#   ./run-custom-nvim.sh --<Tab>       the options
#   ./run-custom-nvim.sh -- <Tab>      what follows is nvim's own: files

_run_custom_nvim() {
    _arguments -S \
        '(1)--path[the neovim checkout to build / run (named form of the first argument)]:checkout:_files -/' \
        '--build[build the dependencies (when needed) and nvim]' \
        '--deps[with --build\: build the dependencies again]' \
        '--no-run[build only, do not start nvim afterwards]' \
        '--show-cmd[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[the help]' \
        '1:file or neovim checkout:_files' \
        '*:file:_files'
}

custom_completion_register _run_custom_nvim run-custom-nvim.sh
