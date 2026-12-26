# Parts for the completion files of python scripts (argparse), mostly $my_notes_path/scripts. Nothing
# here runs a script: the tables are read from its source and kept until the file changes.
#
#   _py_values <description> <NAME> <script>   the entries of a table at the top of the script, NAME =
#                                              (...), [...] or {...}: the first string of every entry,
#                                              the second one on its line as the description
#                                              (CHARTS, FORKS, KEYS)
#   _py_table <NAME> <script>                  reply = those entries, as _describe takes them
#   _py_words <description> <NAME> <script>    every string of a plain list (STEPS, SCOPES)
#   _py_comma_words <description> <NAME>...    a comma separated list of the strings of one or more lists
#                                              of the script words[1], however they are put together
#                                              (constants, A + B, list(A), [name for name, _ in TABLE])
#
# In an _arguments spec they need a space before the name (':chart: _py_values chart CHARTS $file').
#
#   _list_option <option>...       REPLY = the option (nargs='+' or '*') whose values the current word
#                                  is one of, returns 1 when there is none. _arguments' own lists
#                                  (:*-*:) swallow the option that ends them, so a function asks this
#                                  first and completes the values itself
#
#   $_show_cmd_specs               --show-cmd with --cmd-shell, as many of those scripts take them
#   $_py_help_spec                 -h / --help

typeset -ga _show_cmd_specs=(
    '--show-cmd[print the equivalent shell commands only]'
    '--cmd-shell=[the shell of --show-cmd (default bash)]:shell:(bash powershell)'
)
typeset -ga _py_help_spec=('(- *)'{-h,--help}'[print the help]')

# reply = the lines of NAME's table in the file, from NAME = (or NAME: type =) to the bracket that
# closes it
_py_block() {
    local line open close
    local -i depth=0 inside=0
    reply=()
    for line in "${(@f)$(<$2)}"; do
        if (( ! inside )); then
            [[ $line == $1(|:*)' = '[\(\[\{]* ]] || continue
            inside=1
        fi
        reply+=("$line")
        open=${line//[^\(\[\{]} close=${line//[^\)\]\}]}
        (( depth += $#open - $#close ))
        (( depth > 0 )) || break
    done
}

_py_table_read() {
    local line match mbegin mend
    local -a lines entries=()
    _py_block $1 $2
    lines=("${(@)reply[2,-1]}")
    for line in "${(@)lines}"; do
        # an entry starts at the first level: ("key", "text"), Spec("key", "text"), "key": ("text"
        [[ $line =~ "^    [A-Za-z_.]*\\(?[\"']([^\"']+)[\"'](.*)" ]] || continue
        local key=$match[1] rest=$match[2]
        if [[ $rest =~ "[\"']([^\"']+)[\"']" ]]; then
            entries+=("${key//:/\\:}:$match[1]")
        else
            entries+=("${key//:/\\:}")
        fi
    done
    reply=($entries)
}

_py_table() {
    reply=()
    [[ -r $2 ]] && custom_completion_cached "py table $1 $2" $2 -- _py_table_read $1 $2
}

_py_values() {
    local -a reply entries
    _py_table $2 $3
    entries=($reply)
    _describe -V -t values $1 entries
}

_py_words_read() {
    local text
    _py_block $1 $2
    text=${(j: :)reply#*= }
    reply=(${${(M)${(s:,:)text}:#*[\"\']*}//[^A-Za-z0-9_.-]})
}

_py_words() {
    local -a reply
    [[ -r $3 ]] && custom_completion_cached "py words $2 $3" $3 -- _py_words_read $2 $3
    _wanted -V values expl $1 compadd -- $reply
}

_py_comma_words() {
    local descr=$1
    local -a reply
    shift
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "py names $* $words[1]" $words[1] -- _py_argparse_read $words[1] "$@"
    _runner_comma_list values $descr $reply
}

_list_option() {
    local -i at=$(( CURRENT - 1 ))
    REPLY=
    [[ $PREFIX == -* ]] && return 1
    while (( at > 1 )) && [[ $words[at] != -* ]]; do (( at-- )); done
    (( at > 1 && ${@[(Ie)$words[at]]} )) || return 1
    REPLY=$words[at]
}

#   _py_argparse [-f <source>]... [<option or positional>=<action>]...
#                                  completes the args of the python script words[1] from its own
#                                  add_argument calls (-f: from those of other files, for a script
#                                  whose parser is in the modules it imports): the source is parsed (python's ast), never run,
#                                  and kept until the file changes, so new options need no edit here.
#                                  Values: choices (a list, or a list / dict / tuple at the top of the
#                                  script), files or dirs by the name and the help of the option. An
#                                  _arguments action given here wins:
#                                      _py_argparse '--device=_gfx_devices jkg' 'shader=(a b)'
#                                  A script with subcommands (add_parser): the commands first, then the
#                                  options of the one on the line (those of a parser held in another
#                                  way, e.g. parents=[common], for every command)
#                                  Another language's parser (_csargs.zsh): -r <reader> reads the sources
#                                  in place of _py_argparse_read, -a <spec> is one more _arguments spec

# reply = a line per argument: o (option) / p (positional), its names, its value (- none, 1 one,
# + several), repeatable (*), the value's name, the action, the help; separated by \x1f. An eighth
# field n: the value is only read from the next word (no --x=value, no -xvalue). A ninth: the
# subcommand it belongs to (none: every one); a line of kind c holds the subcommands' names.
# With more args than the file: the strings of those lists of the script, a line each
_py_argparse_read() {
    reply=("${(@f)$(python3 -I -S - "$@" 2>/dev/null <<'PY'
import ast, re, sys

tree = ast.parse(open(sys.argv[1], encoding="utf-8").read())
top = {}
for node in tree.body:
    targets = node.targets if isinstance(node, ast.Assign) else [getattr(node, "target", None)]
    for target in targets:
        value = getattr(node, "value", None)
        if isinstance(target, ast.Name) and value is not None:
            top[target.id] = value
        elif isinstance(target, ast.Tuple) and isinstance(value, ast.Tuple):  # A, B = "a", "b"
            top.update((name.id, item) for name, item in zip(target.elts, value.elts) if isinstance(name, ast.Name))


def picked(node, depth):
    """The strings of [x for x in LIST if x not in OTHER] and [name for name, _ in TABLE]."""
    loop = node.generators[0]
    table, target = loop.iter, loop.target
    while isinstance(table, ast.Name) and table.id in top:
        table = top[table.id]
    if isinstance(target, ast.Tuple):
        columns = [getattr(column, "id", "") for column in target.elts]
        if getattr(node.elt, "id", None) not in columns:
            return []
        at = columns.index(node.elt.id)
        rows = [getattr(row, "elts", []) for row in getattr(table, "elts", [])]
        return [w for row in rows if len(row) > at for w in words(row[at], depth + 1)]
    left_out = set()
    for test in loop.ifs:
        if isinstance(test, ast.Compare) and isinstance(test.ops[0], (ast.NotIn, ast.NotEq)):
            left_out.update(words(test.comparators[0], depth + 1))
    return [w for w in words(table, depth + 1) if w not in left_out]


def words(node, depth=0):
    """The strings (or numbers) of a list, tuple, set, dict's keys, or a name of one of those."""
    if depth > 8 or node is None:
        return []
    if isinstance(node, ast.Constant):
        return [] if node.value is None else [str(node.value)]
    if isinstance(node, ast.Name):
        return words(top.get(node.id), depth + 1)
    if isinstance(node, ast.Dict):
        return [w for key in node.keys for w in words(key, depth + 1)]
    if isinstance(node, (ast.List, ast.Tuple, ast.Set)):
        return [w for item in node.elts for w in words(item, depth + 1)]
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
        return words(node.left, depth + 1) + words(node.right, depth + 1)
    if isinstance(node, ast.Call) and node.args and getattr(node.func, "id", "") in ("sorted", "list", "tuple", "set"):
        return words(node.args[0], depth + 1)
    if isinstance(node, ast.Call) and getattr(node.func, "attr", "") == "keys":
        return words(node.func.value, depth + 1)
    if isinstance(node, (ast.ListComp, ast.SetComp, ast.GeneratorExp)):
        return picked(node, depth)
    return []


def text(node, depth=0):
    """A help text: f-strings and % / .format() texts with the constants filled in."""
    if isinstance(node, ast.Constant):
        return str(node.value)
    if isinstance(node, ast.Name) and depth < 4 and node.id in top:
        return text(top[node.id], depth + 1)
    if isinstance(node, ast.JoinedStr):
        return "".join(text(v.value if isinstance(v, ast.FormattedValue) else v, depth + 1) for v in node.values)
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add):
        return text(node.left, depth + 1) + text(node.right, depth + 1)
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Mod):
        values = node.right.elts if isinstance(node.right, ast.Tuple) else [node.right]
        filled = text(node.left, depth + 1)
        for value in values:
            filled = re.sub(r"%[-0-9.]*[sdgfr]", lambda _: text(value, depth + 1), filled, count=1)
        return filled
    return "..."


if len(sys.argv) > 2:
    print("\n".join(dict.fromkeys(w for name in sys.argv[2:] for w in words(top.get(name)))))
    sys.exit()

DIRS = re.compile(r"(^|[-_ ])(dirs?|directory|folder|root)s?$", re.I)
FILES = re.compile(r"(^|[-_ ])(files?|paths?|out|output|log|logs|exe|csv|json|script|image|png|prover|list)$", re.I)


def called(node, name):
    return isinstance(node, ast.Call) and getattr(node.func, "attr", "") == name


# the subcommands with their help, and the variables that hold their parsers: (name, line) -> command
commands, holders = {}, {}
for node in sorted((n for n in ast.walk(tree) if called(n, "add_parser") and n.args), key=lambda n: n.lineno):
    name = text(node.args[0])
    if re.fullmatch(r"[\w-]+", name):
        about = next((text(k.value) for k in node.keywords if k.arg == "help"), "")
        commands[name] = re.sub(r"[^\w ,.()/=+-]", "", " ".join(about.split()))[:80]
for node in ast.walk(tree):
    if isinstance(node, ast.Assign) and isinstance(node.targets[0], ast.Name):
        value = node.value
        name = text(value.args[0]) if called(value, "add_parser") and value.args else ""
        holders.setdefault(node.targets[0].id, []).append((node.lineno, name if name in commands else ""))
if commands:
    listed = " ".join(f'{name}\\:"{about or name}"' for name, about in commands.items())
    print("\x1f".join(["c", " ".join(commands), "1", "", "command", f"(({listed}))", ""]))


def command_of(call):
    before = [held for held in holders.get(getattr(call.func.value, "id", ""), []) if held[0] <= call.lineno]
    return max(before)[1] if before else ""


seen = set()
calls = [n for n in ast.walk(tree) if called(n, "add_argument")]
for call in sorted(calls, key=lambda n: (n.lineno, n.col_offset)):
    names = [a.value for a in call.args if isinstance(a, ast.Constant) and isinstance(a.value, str)]
    command = command_of(call)
    if not names or (command, names[0]) in seen or ("", names[0]) in seen:
        continue
    seen.update((command, name) for name in names)
    kw = {k.arg: k.value for k in call.keywords}
    about = " ".join(text(kw["help"]).split()) if "help" in kw else ""
    if about == "==SUPPRESS==" or getattr(kw.get("help"), "attr", "") == "SUPPRESS":
        continue
    action = text(kw["action"]) if isinstance(kw.get("action"), ast.Constant) else getattr(kw.get("action"), "attr", "")
    nargs = text(kw["nargs"]) if "nargs" in kw else ""
    option = names[0].startswith("-")
    if action == "BooleanOptionalAction":
        names += ["--no-" + n[2:] for n in names if n.startswith("--")]
    value = "1"
    if action in ("store_true", "store_false", "store_const", "append_const", "count", "version", "help", "BooleanOptionalAction"):
        value = "-"
    elif nargs in ("+", "*") or nargs.isdigit() and int(nargs) > 1:
        value = "+"
    label = text(kw["metavar"]) if isinstance(kw.get("metavar"), ast.Constant) else names[-1].lstrip("-")
    label = re.sub(r"(_pos|_positional)$", "", label).lower() or "value"
    numeric = getattr(kw.get("type"), "id", "") in ("int", "float")
    act = ""
    choices = words(kw["choices"]) if "choices" in kw else []
    if choices:
        act = "(" + " ".join(re.sub(r"([\s()\\:'\"])", r"\\\1", c) for c in choices) + ")"
    elif value != "-" and not numeric:
        about_start = about[:60].lower()
        if any(DIRS.search(n) for n in names + [label]) or re.match(r"(the |a |an )?(\w+ )?(dir|directory|folder)\b", about_start):
            act = "_files -/"
        elif any(FILES.search(n) for n in names + [label]) or re.search(r"\b(file|executable|exe|image|log|path)\b", about_start):
            act = "_files"
    repeat = "*" if action in ("append", "count") else ""
    fields = ["o" if option else "p", " ".join(names), value, repeat, label, act, about[:110]]
    print("\x1f".join(fields + ["", command] if command else fields))
PY
)}")
}

# An _arguments action, run by hand for an option with several values
_py_argparse_values() {
    if [[ $2 == \(*\) ]]; then
        _wanted values expl $1 compadd -- ${=${2#\(}%\)}
    elif [[ -n $2 ]]; then
        ${=2}
    else
        _message -e values $1
    fi
}

_py_argparse() {
    local -a reply fields names specs=() lists=()
    local -A actions=() list_actions=() list_labels=()
    local -a sources=() lines=()
    local line override name action help value source reader=_py_argparse_read command= REPLY
    local -i positional=0 rest=0
    while [[ $1 == -[fra] ]]; do
        case $1 in
            -f) sources+=($2) ;;
            -r) reader=$2 ;;
            -a) specs+=("$2") ;;
        esac
        shift 2
    done
    (( $#sources )) || sources=($words[1])
    for override in "$@"; do
        actions[${override%%=*}]=${override#*=}
    done
    for source in $sources; do
        [[ -r $source ]] || { _default; return }
        custom_completion_cached "py argparse $source" $source -- $reader $source
        lines+=($reply)
    done
    for line in $lines; do
        fields=("${(@ps:\x1f:)line}")
        names=(${=fields[2]})
        if [[ $fields[1] == c ]]; then
            command=${${words[2,CURRENT-1]}[(r)(${(j:|:)names})]}
        elif [[ -n $fields[9] && $fields[9] != $command ]]; then
            continue
        fi
        action=$fields[6]
        for name in $names; do
            [[ -n ${actions[$name]} ]] && action=${actions[$name]}
        done
        help=${${${fields[7]//\\/}//\[/(}//\]/)}
        # a function with args needs a space before it, so _arguments passes it nothing else (_files
        # takes what it passes)
        [[ $action == _*\ * && $action != _files* ]] && value=" $action" || value=$action
        if [[ $fields[1] == [cp] ]]; then
            if [[ $fields[3] == + ]]; then
                (( rest++ )) || specs+=("*:${fields[5]//:/\\:}:$value")
            else
                (( ++positional ))
                specs+=("$positional:${fields[5]//:/\\:}:$value")
            fi
            continue
        fi
        if [[ $fields[3] == + ]]; then
            lists+=($names)
            for name in $names; do
                list_actions[$name]=$action
                list_labels[$name]=$fields[5]
            done
        fi
        local exclude="($names)"
        [[ $fields[4] == '*' ]] && exclude='*'
        for name in $names; do
            if [[ $fields[3] == - ]]; then
                specs+=("${exclude}${name}[${help:-option}]")
            elif [[ $fields[8] == n ]]; then
                specs+=("${exclude}${name}[${help:-$fields[5]}]:${fields[5]//:/\\:}:$value")
            elif [[ $name == --* ]]; then
                specs+=("${exclude}${name}=[${help:-$fields[5]}]:${fields[5]//:/\\:}:$value")
            else
                specs+=("${exclude}${name}+[${help:-$fields[5]}]:${fields[5]//:/\\:}:$value")
            fi
        done
    done
    if (( $#lists )) && _list_option $lists; then
        _py_argparse_values "${list_labels[$REPLY]}" "${list_actions[$REPLY]}"
        return
    fi
    if [[ $reader == _py_argparse_read ]]; then
        _arguments -s $specs $_py_help_spec
    else
        _arguments $specs
    fi
}
