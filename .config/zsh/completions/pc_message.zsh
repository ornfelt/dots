# pc_message ($my_notes_path/scripts/bg/pc_message.py): sends a text or a file to one PC over
# tailscale, encrypted, into that PC's inbox; --list / --read show this PC's inbox. The options
# mirror pc_message.py's build_parser(), as the .ps1 twin does.
#
#   python3 pc_message.py <Tab>                  the PCs (the first word, unless --to)
#   python3 pc_message.py lenovo2 --file <Tab>   files
#   python3 pc_message.py --to <Tab>             the PCs
#   python3 pc_message.py --read <Tab>           this PC's inbox, newest first
#
# The PCs come from pc_datasync.zsh's _pc_datasync_pcs ($my_notes_path/env/pc_labels.txt), the
# inbox from ~/Documents/local/datasync/inbox (or PC_DATASYNC_DIR / PC_DATASYNC_LOCAL_ROOT). The
# words after the PC are free text, or one existing file's path (sent as the file): files.

# the PCs, as pc_datasync completes them
_pc_message_pcs() {
    if (( $+functions[_pc_datasync_pcs] )); then
        _pc_datasync_pcs
    else
        _message 'pc (pc_datasync.zsh not loaded)'
    fi
}

# this PC's inbox, newest first
_pc_message_inbox() {
    local inbox=${PC_DATASYNC_DIR:-${PC_DATASYNC_LOCAL_ROOT:-$HOME/Documents/local}/datasync}/inbox
    local -a expl names
    names=($inbox/*(N.om:t))
    (( $#names )) || { _message 'no message in the inbox'; return 1 }
    _wanted messages expl 'message' compadd -V messages -a names
}

_pc_message() {
    local curcontext=$curcontext state state_descr line ret=1
    typeset -A opt_args
    _arguments -C \
        '--to=[the PC (every word is then text)]:pc:_pc_message_pcs' \
        '(-f --file)'{-f,--file}'[send this file (its name goes along, encrypted)]:file:_files' \
        '--text[send the words as text even when they name a file]' \
        '(-l --list)'{-l,--list}'[this PC'\''s inbox, newest first]' \
        '(-r --read)'{-r,--read}'[print a message of this PC'\''s inbox: the newest, or the one whose name contains it]::message:_pc_message_inbox' \
        '(-n --count)'{-n,--count}'[--list: how many]:count:((20\:"the default" 50\:50 200\:200))' \
        '--timeout=[seconds to wait for the PC]:seconds:((30\:"the default" 10\:quick 120\:"a big file on a relay"))' \
        '--show-cmd[print the equivalent command (the POST of the encrypted envelope, or the inbox listing) instead of running]' \
        '--cmd-shell=[the shell for --show-cmd]:shell:((bash\:"bash (the default elsewhere)" powershell\:"PowerShell (the default on Windows)"))' \
        '--no-color[plain output]' \
        $_py_help_spec \
        '*:: :->words' && ret=0
    if [[ $state == words ]]; then
        if (( CURRENT == 1 )) && [[ -z ${opt_args[--to]} ]]; then
            _pc_message_pcs && ret=0
        else
            _files && ret=0
        fi
    fi
    return ret
}

custom_completion_script _pc_message scripts/bg/pc_message.py
