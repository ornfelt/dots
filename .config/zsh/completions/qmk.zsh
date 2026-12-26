# qmk, the QMK CLI (pipx), on my fork of Keychron's qmk_firmware ({code_root_dir}/dev/c/qmk_firmware),
# and the fork's tools/space_log.sh:
#
#   qmk <Tab>                          the subcommands: the CLI's own and the checkout's
#   qmk compile -kb <Tab>              the keyboards (the dirs with a rules.mk)
#   qmk flash -kb keychron/k8_pro/iso/rgb -km <Tab>    the keymaps of that keyboard
#   qmk config user.<Tab>              user.keyboard=, user.keymap=, ...
#   tools/space_log.sh -k <Tab>        the keys to watch
#
# The checkout's subcommands and their args are read from the @cli.subcommand / @cli.argument
# decorators in lib/python/qmk/cli (python's ast, never run), kept until a file there changes; the
# ones that the CLI itself has (setup, clone, config, console, env) are written out here. The
# commands that only the make system calls (hidden=True) are not offered. The checkout is the one
# above the cwd, else the clone; the CLI itself uses user.qmk_home where the cwd has none.

typeset -g _qmk_markers='quantum requirements-dev.txt lib/python/qmk/cli/__init__.py'

# reply = a line per subcommand, `c <name>:<description>`, and per arg, `a <name> <_arguments spec>`
# (separated by \x1f)
_qmk_cli_read() {
    reply=("${(@f)$(python3 -I -S -W ignore - $1/lib/python/qmk/cli 2>/dev/null <<'PY'
import ast, os, re, sys

VALUELESS = ("store_true", "store_false", "store_boolean", "help", "version")
ACTIONS = {"keyboard": " _qmk_keyboards", "keymap": " _qmk_keymaps"}
PATHS = ("normpath", "FileType", "AbsPath")


def text(node):
    if isinstance(node, ast.Constant):
        return str(node.value)
    if isinstance(node, ast.JoinedStr):
        return "".join(text(value) for value in node.values)
    if isinstance(node, ast.BinOp):
        return text(node.left)
    return "..."


def escaped(words, chars):
    return re.sub("([" + re.escape(chars) + "])", r"\\\1", " ".join(words.split()))


def spec(call):
    names = [text(arg) for arg in call.args]
    kw = {k.arg: k.value for k in call.keywords}
    about = escaped(text(kw["help"])[:110] if "help" in kw else names[-1], "[]:")
    label = names[-1].lstrip("-")
    kind = text(kw["action"]) if "action" in kw else ""
    source = ast.unparse(kw["type"]) if "type" in kw else ""
    completer = ast.unparse(kw["completer"]) if "completer" in kw else ""
    suffix = re.search(r"FilesCompleter\('(\.\w+)'\)", completer)
    if "choices" in kw:
        action = "(" + " ".join(ast.literal_eval(kw["choices"])) + ")"
    elif label in ACTIONS:
        action = ACTIONS[label]
    elif suffix:
        action = f'_files -g "*{suffix[1]}"'
    elif "FilesCompleter" in completer or any(path in source for path in PATHS):
        action = "_files"
    else:
        action = ""
    if not names[0].startswith("-"):
        many = "nargs" in kw and text(kw["nargs"]) in "*+"
        yield f"{'*' if many else ''}:{label}:{action}"
        return
    if kind == "store_boolean":
        names += ["--no-" + name[2:] for name in names if name.startswith("--")]
    repeat = "*" if kind == "append" else "(" + " ".join(names) + ")"
    for name in names:
        if kind in VALUELESS:
            yield f"{repeat}{name}[{about}]"
        else:
            yield f"{repeat}{name}{'=' if name.startswith('--') else ''}[{about}]:{label}:{action}"


for folder, _, files in sorted(os.walk(sys.argv[1])):
    for file in sorted(files):
        if not file.endswith(".py"):
            continue
        with open(os.path.join(folder, file), encoding="utf-8") as handle:
            tree = ast.parse(handle.read())
        for node in tree.body:
            calls = [d for d in getattr(node, "decorator_list", []) if isinstance(d, ast.Call)]
            command = [c for c in calls if getattr(c.func, "attr", "") == "subcommand"]
            if not command:
                continue
            hidden = [k.value for k in command[0].keywords if k.arg == "hidden"]
            if hidden and isinstance(hidden[0], ast.Constant) and hidden[0].value:
                continue
            name = node.name.replace("_", "-")
            print(f"c\x1f{name}:{text(command[0].args[0])}")
            for call in calls:
                if getattr(call.func, "attr", "") == "argument":
                    for line in spec(call):
                        print(f"a\x1f{name}\x1f{line}")
PY
)}")
}

# reply = the lines of _qmk_cli_read of the checkout $1
_qmk_cli() {
    custom_completion_cached "qmk cli $1" $1/lib/python/qmk/cli/**/*.py(N) -- _qmk_cli_read $1
}

# --- the values ----------------------------------------------------------------------------------

_qmk_keyboards_read() {
    reply=($1/keyboards/**/rules.mk~*/keymaps/*(N:h))
    reply=(${reply#$1/keyboards/})
}

_qmk_keyboards() {
    local -a reply expl
    [[ -n $_qmk_root ]] || return 1
    custom_completion_cached "qmk keyboards $_qmk_root" $_qmk_root/keyboards $_qmk_root/keyboards/*(N/) -- \
        _qmk_keyboards_read $_qmk_root
    _wanted keyboards expl 'keyboard' _multi_parts "$@" / reply
}

# the keymaps of the keyboard on the line, else of the cwd's: its keymaps dir and those above it
_qmk_keymaps() {
    local dir word keyboard=
    local -a names=() expl
    local -i at
    [[ -n $_qmk_root ]] || return 1
    for (( at = 2; at <= $#words; at++ )); do
        case $words[at] in
            -kb|--keyboard) keyboard=$words[at+1] ;;
            --keyboard=*|user.keyboard=*) keyboard=${words[at]#*=} ;;
        esac
    done
    if [[ -n $keyboard ]]; then
        dir=$_qmk_root/keyboards/$keyboard
    elif [[ $PWD/ == $_qmk_root/keyboards/* ]]; then
        dir=$PWD
    else
        # no keyboard named: user.keyboard's, which only the CLI knows
        names=($_qmk_root/keyboards/**/keymaps/*/keymap.(c|json)(N:h:t))
    fi
    while [[ -n $dir && $dir != $_qmk_root/keyboards && $dir != / ]]; do
        names+=($dir/keymaps/*/keymap.(c|json)(N:h:t))
        dir=${dir:h}
    done
    _wanted keymaps expl 'keymap' compadd -- ${(u)names}
}

# qmk config: section.key prints a value, section.key=value sets it, section.key=None deletes it
_qmk_config_values() {
    local -a expl
    if compset -P 1 '(user|compile|flash).keyboard='; then
        _qmk_keyboards
    elif compset -P 1 '(user|compile|flash).keymap='; then
        _qmk_keymaps
    elif compset -P 1 'user.(qmk_home|overlay_dir)='; then
        _files -/
    elif compset -P 1 '*='; then
        _message 'value (None deletes it)'
    else
        local -a keys=(user.{keyboard,keymap,qmk_home,overlay_dir,name,developer} {compile,flash}.{keyboard,keymap,parallel})
        _wanted keys expl 'config key' compadd -S '=' -q -a keys
    fi
}

# --- the CLI -------------------------------------------------------------------------------------

_qmk_general=(
    '(- *)'{-V,--version}'[print the version]'
    '(-v --verbose)'{-v,--verbose}'[more logging]'
    '--interactive[interactive mode even when stdout is no tty]'
    '--config-file=[the configuration file]:file:_files'
    '--log-file=[write the log to this file]:file:_files'
    '--log-file-level=[the level of the log file]:level:(debug info warning error critical)'
    '--log-fmt=[the format of the printed log]:format:'
    '--log-file-fmt=[the format of the log file]:format:'
    '--datetime-fmt=[the format of the times]:format:'
    '(--color --no-color)'{--color,--no-color}'[color in the output]'
    '(--unicode --no-unicode)'{--unicode,--no-unicode}'[unicode log levels]'
)
typeset -ga _qmk_general

_qmk_commands() {
    local -a reply commands=(
        'config:read or write the configuration (section.key=value)'
        'setup:set the computer up for qmk_firmware'
        'console:the debug output of the usb hid devices'
        'env:the environment qmk uses'
        'clone:clone a qmk_firmware fork'
    )
    if [[ -n $_qmk_root ]]; then
        _qmk_cli $_qmk_root
        commands+=(${${(M)reply:#c$'\x1f'*}#c$'\x1f'})
    fi
    _describe -t commands 'qmk command' commands
}

# the args of the subcommand $1
_qmk_args() {
    local -a reply specs=()
    local fork='fork of qmk_firmware (default qmk/qmk_firmware)' branch='[the branch to clone]:branch:(master)'
    case $1 in
        config)
            specs=(
                '(-a --all)'{-a,--all}'[every option, the defaults too]'
                '(-o --output)'{-o,--output=}'[write the configuration to this file]:file:_files'
                '(-ro --read-only)'{-ro,--read-only}'[change nothing]'
                '*:key or key=value:_qmk_config_values'
            ) ;;
        setup)
            specs=(
                '(-n --no -y --yes)'{-n,--no}'[answer no to every question]'
                '(-n --no -y --yes)'{-y,--yes}'[answer yes to every question]'
                '--baseurl=[the url all git operations start from]:url:(https\://github.com)'
                "(-b --branch)-b$branch" "(-b --branch)--branch=$branch"
                '(-H --home)'{-H,--home=}'[where the firmware is]:dir:_files -/'
                "1:$fork:"
            ) ;;
        clone)
            specs=(
                '--baseurl=[the url all git operations start from]:url:(https\://github.com)'
                "(-b --branch)-b$branch" "(-b --branch)--branch=$branch"
                "1:$fork:" '2:dir to clone to:_files -/'
            ) ;;
        console)
            specs=(
                '(--bootloaders --no-bootloaders)'{--bootloaders,--no-bootloaders}'[show the bootloaders]'
                '(-d --device)'{-d,--device=}'[the device, pid\:vid\[\:index\]]:device:'
                '(-l --list)'{-l,--list}'[list the hid_listen devices]'
                '(-n --numeric)'{-n,--numeric}'[VID / PID in place of the names]'
                '(-t --timestamp)'{-t,--timestamp}'[the time of every message]'
                '(-w --wait)'{-w,--wait=}'[seconds between the checks]:seconds:(1 2 5)'
            ) ;;
        env) specs=('1:variable:(QMK_HOME QMK_FIRMWARE QMK_USERSPACE QMK_DISTRIB_DIR QMK_PATH_PREFIX)') ;;
        *)
            [[ -n $_qmk_root ]] || { _files; return }
            _qmk_cli $_qmk_root
            specs=(${${(M)reply:#a$'\x1f'$1$'\x1f'*}#a$'\x1f'$1$'\x1f'})
            ;;
    esac
    _arguments $specs $_py_help_spec
}

_qmk() {
    local REPLY _qmk_root=
    local curcontext=$curcontext state state_descr line
    typeset -A opt_args
    custom_completion_root dev/c/qmk_firmware ${=_qmk_markers} && _qmk_root=$REPLY
    _arguments -C $_qmk_general $_py_help_spec '1:command:_qmk_commands' '*:: :->args' && return
    [[ $state == args ]] && _qmk_args $line[1]
}
custom_completion_register _qmk qmk

# --- keyboards/keychron/k8_pro/iso/rgb/keymaps/ornfelt/tools/space_log.sh ------------------------

_qmk_space_log() {
    _sh_argparse '--out=_files' '--key=(space enter esc tab backspace leftshift leftctrl a e n)' \
        '--gap=(60 40 80)' '--long=(660 500)'
}
custom_completion_script _qmk_space_log tools/space_log.sh
