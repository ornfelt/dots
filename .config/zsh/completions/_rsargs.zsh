# Rust programs whose args are clap's derive types: #[derive(Parser)], Subcommand enums at any depth,
# Args, ValueEnum, with #[arg] / #[command] (clap 3's #[clap] and structopt too). Nothing here builds
# or runs a program: its source is parsed (python, never compiled) and kept until a file changes.
#
#   _rs_clap [-f <source>]... [<name>=<action>]...
#       completes the program words[1] from the clap types of the given main sources (a binary's
#       main.rs) and the modules they declare (mod x;), the type it calls ::parse() on the root (else
#       a Parser no other type holds): its subcommands, then the options and
#       positionals of the subcommand on the line, with their doc comments as descriptions.
#       Values: a ValueEnum's variants, value_parser = [..] lists, true / false for an Option<bool>,
#       files for a PathBuf (dirs by its name). An _arguments action given here wins, by an
#       option's name or a positional's field name, behind its subcommands for one of them only:
#           _rs_clap -f $root/src/main.rs '--map=_wow_maps classic' 'scan/map=(Azeroth Kalimdor)'
#       Returns 1 when the sources have no clap types.
#   _rs_clap_bin <dir of a package or workspace> <binary>
#       REPLY = the main source of the binary: a [[bin]] path, src/bin/<name>.rs,
#       src/bin/<name>/main.rs or the src/main.rs of the package of that name; returns 1 for none

# reply = the files the reader reads: the sources and the module files that name a clap derive
_rs_clap_files() {
    reply=(${(f)"$(_rs_clap_python --files "$@")"})
}

# reply = a line per subcommand, option and positional (the python header says the fields)
_rs_clap_read() {
    reply=(${(f)"$(_rs_clap_python "$@")"})
}

# The subcommands of the level, for the spec of its command word
_rs_clap_commands() {
    _describe -t commands 'command' _rs_clap_level_commands
}

_rs_clap() {
    local -a sources=() reply files lines fields names specs=() _rs_clap_level_commands=()
    local -A actions=() valued=() command_of=() level_commands=() required=()
    local line override key name action value help exclude word level= sep=$'\x1f' label
    local -i at start=1 count=0 dashdash=0 positional
    while [[ $1 == -f ]]; do
        sources+=($2)
        shift 2
    done
    (( $#sources )) || return 1
    for override in "$@"; do
        actions[${override%%=*}]=${override#*=}
    done
    custom_completion_cached "rs clap files $sources" $sources -- _rs_clap_files $sources
    files=($reply)
    (( $#files )) || return 1
    custom_completion_cached "rs clap $sources" $files -- _rs_clap_read $files
    lines=($reply)
    (( $#lines )) || return 1
    # what the walk over the line needs: the options with a value, the subcommands and how many
    # positionals come before them, per level
    for line in $lines; do
        fields=("${(@ps:\x1f:)line}")
        case $fields[2] in
            c)
                names=(${=fields[3]})
                for name in $names; do
                    key="$fields[1]$sep$name"
                    command_of[$key]=$names[1]
                done
                level_commands[@$fields[1]]+=" $fields[3]" ;;
            o)
                [[ $fields[4] == - ]] && continue
                for name in ${=fields[3]}; do
                    key="$fields[1]$sep$name"
                    valued[$key]=1
                    [[ $fields[5] == *g* ]] && valued[$sep$name]=1
                done ;;
            p)
                key=@$fields[1]
                [[ $fields[4] == + || $fields[5] == *\?* ]] || (( required[$key]++ )) ;;
        esac
    done
    # the subcommand on the line: positionals first, then a word that names a subcommand
    for (( at = 2; at < CURRENT; at++ )); do
        word=$words[at]
        if (( dashdash )); then
            (( count++ ))
            continue
        fi
        if [[ $word == -- ]]; then
            dashdash=1
        elif [[ $word == -* ]]; then
            [[ $word == *=* ]] && continue
            key="$level$sep$word"
            (( ${+valued[$key]} || ${+valued[$sep$word]} )) && (( at++ ))
        else
            key="$level$sep$word"
            if (( count >= ${required[@$level]:-0} )) && (( ${+command_of[$key]} )); then
                level=${level:+$level }${command_of[$key]}
                start=at
                count=0
            else
                (( count++ ))
            fi
        fi
    done
    # the level's specs
    positional=0
    for line in $lines; do
        fields=("${(@ps:\x1f:)line}")
        [[ $fields[2] == c ]] && continue
        if [[ $fields[1] != $level ]]; then
            # a global option of a level above
            [[ $fields[2] == o && $fields[5] == *g* && ( -z $fields[1] || $level == $fields[1]\ * ) ]] || continue
        fi
        names=(${=fields[3]})
        action=$fields[7]
        for key in $names ${level:+${level// //}/$^names}; do
            (( ${+actions[$key]} )) && action=${actions[$key]}
        done
        help=${${${fields[8]//\\/}//\[/(}//\]/)}
        label=${${fields[6]:-value}//:/\\:}
        [[ $action == _*\ * && $action != _files* ]] && value=" $action" || value=$action
        if [[ $fields[2] == p ]]; then
            if [[ $fields[4] == + ]]; then
                specs+=("*:$label:$value")
            elif [[ $fields[5] == *\?* ]]; then
                # optional positionals before a subcommand would take its place
                [[ -n ${level_commands[@$level]} ]] && continue
                specs+=("$(( ++positional ))::$label:$value")
            else
                specs+=("$(( ++positional )):$label:$value")
            fi
            continue
        fi
        exclude="($names)"
        [[ $fields[5] == *\** ]] && exclude='*'
        for name in $names; do
            if [[ $fields[4] == - ]]; then
                specs+=("${exclude}${name}[${help:-option}]")
            elif [[ $name == --* ]]; then
                specs+=("${exclude}${name}=[${help:-$label}]:$label:$value")
            else
                specs+=("${exclude}${name}+[${help:-$label}]:$label:$value")
            fi
        done
    done
    if [[ -n ${level_commands[@$level]} ]]; then
        for line in $lines; do
            fields=("${(@ps:\x1f:)line}")
            [[ $fields[2] == c && $fields[1] == $level ]] || continue
            names=(${=fields[3]})
            _rs_clap_level_commands+=("${names[1]//:/\\:}:${fields[4]:-command}")
        done
        _rs_clap_level_commands+=('help:print the help of a command')
        specs+=("$(( positional + 1 )):command: _rs_clap_commands")
    fi
    (( ${specs[(I)*--help*]} )) || specs+=('(- *)'{-h,--help}'[print the help]')
    words=($words[1] "${(@)words[start+1,-1]}")
    (( CURRENT -= start - 1 ))
    _arguments -s $specs
    return 0
}

_rs_clap_bin() {
    local root=$1 bin=$2 entry dir toml line name= main
    local -a reply
    custom_completion_cached "cargo packages $root" $root/Cargo.toml \
        $root/{crates,tools,apps,contrib,modules,targets}(N/) -- _runner_cargo_packages_read $root
    for entry in $reply; do
        dir=$root/${entry#*:}
        dir=${dir%/}
        for main in $dir/src/bin/$bin.rs $dir/src/bin/$bin/main.rs; do
            [[ -f $main ]] && { REPLY=$main; return 0 }
        done
        # [[bin]] name = "...", path = "..."
        toml=$dir/Cargo.toml
        if [[ $(<$toml) == *'[[bin]]'* ]]; then
            name=
            for line in "${(@f)$(<$toml)}"; do
                if [[ $line == \[* ]]; then
                    name=
                elif [[ $line =~ '^name[[:space:]]*=[[:space:]]*"([^"]+)"' ]]; then
                    name=$match[1]
                elif [[ $name == $bin && $line =~ '^path[[:space:]]*=[[:space:]]*"([^"]+)"' && -f $dir/$match[1] ]]; then
                    REPLY=$dir/$match[1]
                    return 0
                fi
            done
        fi
        if [[ ${entry%%:*} == $bin && -f $dir/src/main.rs ]]; then
            REPLY=$dir/src/main.rs
            return 0
        fi
    done
    REPLY=
    return 1
}

# The reader: _rs_clap_python [--files] <source>...
_rs_clap_python() {
    python3 -I -S - "$@" 2>/dev/null <<'PY'
import os, re, sys

# Rust clap derive types, read from the source (never built or run). argv: the main source files.
# Output: a line per item, fields separated by \x1f:
#   <subcommand path> c <names> <help>                      a subcommand of the path
#   <subcommand path> o|p <names> <value> <flags> <label> <action> <help>
# value: - none, 1 one, + several; flags: * repeatable, g global; path: the subcommand names from the
# root, separated by spaces ("" for the root). With --files: only the source files it would read.

DERIVES = ("Parser", "Args", "Subcommand", "ValueEnum", "StructOpt")
CLAP = re.compile(r"derive\s*\([^)]*\b(Parser|Args|Subcommand|ValueEnum|StructOpt)\b")


TOKENS = re.compile(r'''r(#*)".*?"\1|"(?:\\.|[^"\\])*"|'(?:\\.|[^\\'])'|//[^\n]*|/\*.*?\*/''', re.S)


def strip(text):
    """The text with // and /* */ comments blanked (/// kept), strings left as they are."""
    def blank(m):
        token = m.group(0)
        if token.startswith("/*") or token.startswith("//") and (not token.startswith("///") or token.startswith("////")):
            return re.sub(r"[^\n]", " ", token)
        return token
    return TOKENS.sub(blank, text)


def skip_string(text, i):
    """The index after the string, char literal or // comment at i (i itself when there is none)."""
    if text.startswith("//", i):
        end = text.find("\n", i)
        return len(text) if end < 0 else end
    m = re.match(r'r(#*)"', text[i:i + 8])
    if m and (i == 0 or not (text[i - 1].isalnum() or text[i - 1] == '_')):
        end = text.find('"' + m.group(1), i + len(m.group(0)))
        return len(text) if end < 0 else end + 1 + len(m.group(1))
    if text[i] == '"':
        j = i + 1
        while j < len(text) and text[j] != '"':
            j += 2 if text[j] == '\\' else 1
        return j + 1
    m = re.match(r"'(\\.|[^\\'])'", text[i:i + 4])
    return i + len(m.group(0)) if m else i


def closing(text, i):
    """The index of the bracket that closes the one at i."""
    pairs = {"(": ")", "[": "]", "{": "}", "<": ">"}
    stack = [pairs[text[i]]]
    j = i + 1
    while j < len(text) and stack:
        after = skip_string(text, j)
        if after != j:
            j = after
            continue
        c = text[j]
        if c in "([{":
            stack.append(pairs[c])
        elif c == "<" and stack[-1] == ">":
            stack.append(">")
        elif c in ")]}" or (c == ">" and stack[-1] == ">" and text[j - 1] != "-"):
            stack.pop()
        j += 1
    return j - 1


def split_top(text, sep=","):
    """The parts of text between the separators outside brackets, angle brackets and strings."""
    parts, depth, start, j = [], 0, 0, 0
    while j < len(text):
        after = skip_string(text, j)
        if after != j:
            j = after
            continue
        c = text[j]
        if c in "([{<":
            if c != "<" or depth or re.match(r"[\w:]", text[j - 1:j] or " "):
                depth += 1
        elif c in ")]}" or (c == ">" and depth and text[j - 1] != "-"):
            depth -= 1
        elif c == sep and depth == 0:
            parts.append(text[start:j])
            start = j + 1
        j += 1
    parts.append(text[start:])
    return [p.strip() for p in parts if p.strip()]


def unquote(value):
    value = value.strip()
    m = re.fullmatch(r'(r?)#*"(.*?)"#*', value, re.S)
    if m:
        text = m.group(2)
        if not m.group(1):
            # a \ at the end of a line joins it with the next one, leading blanks dropped
            text = re.sub(r"\\\n\s*", "", text).replace("\\n", " ").replace('\\"', '"')
        return text
    m = re.fullmatch(r"'(.)'", value)
    return m.group(1) if m else value


def attr_args(attr):
    """key -> value of #[arg(long, short = 'x', ...)], a bare key -> True."""
    m = re.match(r"#\[\s*(\w+)\s*\((.*)\)\s*\]$", attr, re.S)
    if not m:
        return None, {}
    args = {}
    for part in split_top(m.group(2)):
        if "=" in part and not part.startswith("="):
            key, _, value = part.partition("=")
            args.setdefault(key.strip(), value.strip())
        else:
            args[part.strip()] = True
    return m.group(1), args


def members(body):
    """[(docs, attrs, text)] of a struct's fields or an enum's variants."""
    out, docs, attrs, i, n = [], [], [], 0, len(body)
    while i < n:
        if body[i].isspace() or body[i] == ",":
            i += 1
        elif body.startswith("///", i):
            end = body.find("\n", i)
            end = n if end < 0 else end
            docs.append(body[i + 3:end].strip())
            i = end
        elif body.startswith("#[", i):
            end = closing(body, i + 1)
            attrs.append(body[i:end + 1])
            i = end + 1
        else:
            j, depth, angles = i, 0, 0
            while j < n:
                after = skip_string(body, j)
                if after != j:
                    j = after
                    continue
                c = body[j]
                if c in "([{":
                    depth += 1
                elif c in ")]}":
                    depth -= 1
                elif c == "<" and depth == 0 and re.match(r"[\w:]", body[j - 1]):
                    angles += 1
                elif c == ">" and depth == 0 and angles and body[j - 1] != "-":
                    angles -= 1
                elif c == "," and depth == 0 and angles == 0:
                    break
                j += 1
            out.append((docs, attrs, body[i:j].strip()))
            docs, attrs, i = [], [], j + 1
    return out


def items(text):
    """name -> (kind struct / enum, derives, docs, attrs, body) of the clap types of a source."""
    found = {}
    for m in re.finditer(r"#\[\s*derive\s*\(([^)]*)\)\s*\]", text):
        derives = {d.strip().split("::")[-1] for d in m.group(1).split(",")}
        if not derives & set(DERIVES):
            continue
        # the docs and attributes around the derive, up to the item
        start = m.start()
        before = text[:start].rstrip()
        docs, attrs = [], []
        lines = before.split("\n")
        while lines:
            line = lines[-1].strip()
            if line.startswith("///"):
                docs.insert(0, line[3:].strip())
            elif line.startswith("#[") and line.endswith("]"):
                attrs.insert(0, line)
            elif not line:
                pass
            else:
                break
            lines.pop()
        rest = text[m.end():]
        j = 0
        while True:
            head = re.match(r"\s*(///[^\n]*|#\[)", rest[j:])
            if not head:
                break
            if head.group(1).startswith("///"):
                docs.append(head.group(1)[3:].strip())
                j += head.end()
            else:
                k = j + head.end() - 2
                end = closing(rest, k + 1)
                attrs.append(rest[k:end + 1])
                j = end + 1
        decl = re.match(r"\s*(?:pub(?:\([^)]*\))?\s+)?(struct|enum)\s+(\w+)\s*(<[^{;(]*>)?\s*(?:where[^{]*)?([{(;])", rest[j:])
        if not decl:
            continue
        body = ""
        if decl.group(4) == "{":
            at = j + decl.end() - 1
            body = rest[at + 1:closing(rest, at)]
        found[decl.group(2)] = (decl.group(1), derives, docs, attrs, body)
    return found


def help_text(docs, attrs=()):
    for attr in attrs:
        _, args = attr_args(attr)
        for key in ("help", "about"):
            if isinstance(args.get(key), str) and args[key].startswith(("\"", "r")):
                return unquote(args[key])
    para = []
    for line in docs:
        if not line:
            if para:
                break
            continue
        para.append(line)
    text = " ".join(para)
    text = re.sub(r"`([^`]*)`", r"\1", text)
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    text = re.sub(r"\[`?([^\]`]*)`?\]", r"\1", text)
    # the first sentence, as clap's short help
    m = re.match(r"(.+?(?<!\be\.g)(?<!\bi\.e)(?<!\betc)[.!?])(\s+[A-Z]|$)", text)
    text = m.group(1) if m and len(m.group(1)) > 20 else text
    return " ".join(text.rstrip(".").split())[:110]


def kebab(name):
    name = name[2:] if name.startswith("r#") else name
    if "_" in name or name.islower():
        return name.replace("_", "-").lower()
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])", "-", name).lower()


def merged(attrs, keys=("arg", "clap", "command", "structopt", "value")):
    out = {}
    for attr in attrs:
        kind, args = attr_args(attr)
        if kind in keys:
            for key, value in args.items():
                out.setdefault(key, value)
    return out


def strings(value):
    return [unquote(s) for s in re.findall(r'"(?:\\.|[^"\\])*"', value)]


DIRS = re.compile(r"(^|[-_ ])(dirs?|directory|folder|root|checkout|cwd)s?$", re.I)
FILES = re.compile(r"(^|[-_ ])(files?|paths?|input|out|output|log|logs|exe|csv|json|script|image|png|manifest|config)$", re.I)


class Reader:
    def __init__(self, files):
        self.types = {}
        self.parsed = []
        for path in files:
            try:
                raw = open(path, encoding="utf-8", errors="replace").read()
            except OSError:
                continue
            if not CLAP.search(raw):
                continue
            text = strip(raw)
            self.parsed += re.findall(r"\b(\w+)\s*::\s*(?:try_)?(?:parse|parse_from|from_args|from_iter)\s*\(", text)
            for name, item in items(text).items():
                self.types.setdefault(name, item)
        self.lines = []
        self.depth = 0

    def value_enum(self, type_name):
        item = self.types.get(type_name)
        if not item or item[0] != "enum" or not item[1] & {"ValueEnum", "ArgEnum"}:
            return None
        values = []
        for docs, attrs, text in members(item[4]):
            args = merged(attrs, ("value", "clap", "arg"))
            if args.get("skip") or args.get("hide") is True or args.get("hide") == "true":
                continue
            name = unquote(args["name"]) if isinstance(args.get("name"), str) else kebab(re.match(r"\w+", text).group(0))
            values.append((name, help_text(docs)))
        return values

    def emit(self, path, kind, *fields):
        self.lines.append("\x1f".join([path, kind] + [f.replace("\x1f", " ").replace("\n", " ") for f in fields]))

    def struct_args(self, type_name, path, globals_only=False):
        item = self.types.get(type_name)
        if not item or item[0] != "struct":
            return
        self.fields(item[4], path)

    def fields(self, body, path):
        for docs, attrs, text in members(body):
            m = re.match(r"(?:pub(?:\([^)]*\))?\s+)?(r#\w+|\w+)\s*:\s*(.+)$", text, re.S)
            if not m:
                continue
            name, ty = m.group(1), " ".join(m.group(2).split())
            args = merged(attrs, ("arg", "clap", "structopt", "command"))
            if args.get("skip"):
                continue
            inner = re.sub(r"^Option<(.*)>$", r"\1", ty)
            if args.get("subcommand"):
                self.subcommands(re.sub(r"^Box<(.*)>$", r"\1", inner), path)
                continue
            if args.get("flatten"):
                self.struct_args(inner.split("::")[-1], path)
                continue
            if args.get("hide") is True or args.get("hide") == "true":
                continue
            self.argument(name, ty, docs, attrs, args, path)

    def argument(self, name, ty, docs, attrs, args, path):
        optional = ty.startswith("Option<")
        inner = re.sub(r"^Option<(.*)>$", r"\1", ty)
        many = inner.startswith("Vec<")
        inner = re.sub(r"^Vec<(.*)>$", r"\1", inner)
        base = inner.split("::")[-1].strip()
        names = []
        if args.get("long") is True:
            names.append("--" + kebab(name))
        elif isinstance(args.get("long"), str):
            names.append("--" + unquote(args["long"]))
        if args.get("short") is True:
            names.append("-" + kebab(name)[0])
        elif isinstance(args.get("short"), str):
            names.append("-" + unquote(args["short"]))
        for key in ("alias", "visible_alias"):
            if isinstance(args.get(key), str):
                names.append("--" + unquote(args[key]))
        for key in ("aliases", "visible_aliases"):
            if isinstance(args.get(key), str):
                names += ["--" + s for s in strings(args[key])]
        for key in ("short_alias", "visible_short_alias"):
            if isinstance(args.get(key), str):
                names.append("-" + unquote(args[key]))
        option = bool(names)
        action = str(args.get("action", "")).split("::")[-1]
        count = action == "Count"
        value = "1"
        if option and (base == "bool" and not optional and action not in ("Set", "Append") or count or action in ("SetTrue", "SetFalse", "Help", "Version")):
            value = "-"
        elif many or action == "Append" or re.match(r"\d*\.\.", str(args.get("num_args", ""))):
            value = "+"
        flags = ""
        if option and (many or count or action == "Append"):
            flags += "*"
        if args.get("global") is True or args.get("global") == "true":
            flags += "g"
        label = unquote(args["value_name"]) if isinstance(args.get("value_name"), str) else kebab(name).replace("-", " ")
        act = ""
        values = None
        parser = args.get("value_parser")
        if isinstance(parser, str) and "[" in parser and strings(parser):
            values = [(s, "") for s in strings(parser)]
        if values is None and isinstance(args.get("possible_values"), str):
            values = [(s, "") for s in strings(args["possible_values"])]
        if values is None:
            values = self.value_enum(base)
        if values:
            act = "((" + " ".join(re.sub(r"([\s()\\:'\"])", r"\\\1", v) + ("\\:" + re.sub(r"([\s()\\:'\"])", r"\\\1", d) if d else "")
                                  for v, d in values) + "))"
        elif base == "bool" and value != "-":
            act = "(true false)"
        elif value != "-":
            label_words = names + [label, name]
            if base in ("PathBuf", "Path", "Utf8PathBuf") or base == "OsString" and any(FILES.search(n) or DIRS.search(n) for n in label_words):
                act = "_files -/" if any(DIRS.search(n) for n in label_words) else "_files"
            elif base in ("String", "str", "&str") or base == "":
                about = help_text(docs).lower()[:60]
                if any(DIRS.search(n) for n in label_words) or re.match(r"(the |a |an )?((output|input|data|base|working|build|target|source) )?(dir|directory|folder)\b", about):
                    act = "_files -/"
                elif any(FILES.search(n) and not re.search(r"paths?$", n, re.I) for n in label_words):
                    act = "_files"
        about = help_text(docs, attrs)
        default = args.get("default_value") or args.get("default_value_t")
        if isinstance(default, str) and default not in ("true", "false") and value != "-":
            shown = unquote(default)
            if shown and len(shown) < 30 and "(" not in shown and "::" not in shown:
                about = (about + " " if about else "") + "(default " + shown + ")"
        if not option:
            if optional or many or default:
                flags += "?"
            names = [name]
        self.emit(path, "o" if option else "p", " ".join(names), value, flags, label, act, about[:120])

    def subcommands(self, type_name, path):
        item = self.types.get(type_name.split("::")[-1].strip())
        if not item or item[0] != "enum" or self.depth > 8:
            return
        self.depth += 1
        for docs, attrs, text in members(item[4]):
            m = re.match(r"(\w+)\s*(.*)$", text, re.S)
            if not m:
                continue
            variant, shape = m.group(1), m.group(2).strip()
            args = merged(attrs, ("command", "clap", "structopt"))
            if args.get("skip") or args.get("hide") is True or args.get("hide") == "true":
                continue
            if args.get("external_subcommand"):
                continue
            if args.get("flatten") and shape.startswith("("):
                self.subcommands(shape[1:-1].strip(), path)
                continue
            name = unquote(args["name"]) if isinstance(args.get("name"), str) else kebab(variant)
            names = [name]
            for key in ("alias", "visible_alias"):
                if isinstance(args.get(key), str):
                    names.append(unquote(args[key]))
            for key in ("aliases", "visible_aliases"):
                if isinstance(args.get(key), str):
                    names += strings(args[key])
            self.emit(path, "c", " ".join(names), help_text(docs, attrs))
            sub = (path + " " + name).strip()
            if shape.startswith("{"):
                self.fields(shape[1:-1], sub)
            elif shape.startswith("("):
                inner = shape[1:-1].strip()
                if args.get("subcommand"):
                    self.subcommands(inner, sub)
                else:
                    self.struct_args(inner.split("::")[-1], sub)
                    inner_item = self.types.get(inner.split("::")[-1])
                    if inner_item and inner_item[0] == "enum" and "Subcommand" in inner_item[1]:
                        self.subcommands(inner, sub)
        self.depth -= 1

    def root(self):
        """The type main parses: the one ::parse() is called on, else a Parser no other type uses."""
        roots = [n for n, i in self.types.items() if i[1] & {"Parser", "StructOpt"}]
        called = [n for n in self.parsed if n in roots]
        if called:
            roots = called[:1]
        else:
            used = " ".join(i[4] for i in self.types.values())
            roots = [n for n in roots if not re.search(r"\b%s\b" % n, used)] or roots
        if not roots:
            return
        name, item = roots[0], self.types[roots[0]]
        if item[0] == "enum":
            self.subcommands(name, "")
            return
        cmd = merged(item[3], ("command", "clap", "structopt"))
        if cmd.get("version"):
            self.emit("", "o", "-V --version", "-", "", "", "", "print the version")
        self.fields(item[4], "")


def module_files(main):
    """The main source and the files of the modules it declares (mod x;), recursively."""
    out, todo = [], [os.path.abspath(main)]
    while todo:
        path = todo.pop()
        if path in out or not os.path.isfile(path):
            continue
        out.append(path)
        try:
            text = strip(open(path, encoding="utf-8", errors="replace").read())
        except OSError:
            continue
        base = os.path.dirname(path)
        stem = os.path.splitext(os.path.basename(path))[0]
        if stem not in ("main", "lib", "mod"):
            base = os.path.join(base, stem)
        for m in re.finditer(r"(?m)^\s*(?:#\[path\s*=\s*\"([^\"]+)\"\]\s*)?(?:pub(?:\([^)]*\))?\s+)?mod\s+(\w+)\s*;", text):
            if m.group(1):
                todo.append(os.path.join(os.path.dirname(path), m.group(1)))
                continue
            for candidate in (os.path.join(base, m.group(2) + ".rs"), os.path.join(base, m.group(2), "mod.rs")):
                if os.path.isfile(candidate):
                    todo.append(candidate)
                    break
        if len(out) > 300:
            break
    return out


if __name__ == "__main__":
    if sys.argv[1] == "--files":
        seen = []
        for main in sys.argv[2:]:
            seen += [f for f in module_files(main) if f not in seen]
        # only the files that name clap at all
        print("\n".join(f for f in seen if f in sys.argv[2:] or re.search(r"derive\([^)]*\b(Parser|Args|Subcommand|ValueEnum|StructOpt)\b", open(f, encoding="utf-8", errors="replace").read())))
        sys.exit()
    reader = Reader(sys.argv[1:])
    reader.root()
    print("\n".join(reader.lines))
PY
}
