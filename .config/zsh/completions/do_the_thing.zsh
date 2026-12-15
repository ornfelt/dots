# do_the_thing.py ({my_notes_path}/scripts/files/git_scripts), .do_the_thing: stage everything,
# commit with the message file, push, empty the file.
#
#   do_the_thing.sh --file <Tab>

_do_the_thing() {
    _arguments \
        '(-C --directory 1)'{-C+,--directory=}'[the repository, as the positional]:repo:_files -/' \
        '(-f --file)'{-f+,--file=}'[the commit message file (default commit_message.txt)]:message file:_files' \
        '--keep-message[do not empty the message file]' \
        '--no-push[commit only]' \
        '(-n --debug --dry-run)'{-n,--debug,--dry-run}'[print the commands only]' \
        '(- *)--version[print the version]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-C --directory)1:repo:_files -/'
}

custom_completion_script _do_the_thing my_scripts/2025/do_the_thing.sh git_scripts/do_the_thing.py
