# The args of C# programs with a hand-written parser, read from its source as _py_argparse
# (_pyargs.zsh) reads a python script's: the source is parsed, never built or run, and kept until the
# file changes, so new options need no edit of a completion file.
#
#   _cs_argparse -f <source>... [-a <spec>]... [<option>=<action>]...
#
# What it finds in the source:
#   options       case "-e": case "--env":, case "-h" or "--help":, a == "--url", a is "-v" or "--verbose",
#                 args.Contains("--recreate"), GetIntArg(args, "--rows", 1000)
#   a value       the code of the option reads one (Next(), Value(..), args[++i], ...), as the next word,
#                 and as --x=value where the parser splits at the =
#   its values    the cases of the option's own switch, or of the function it gives the value to
#                 (ParseSort(Value(..))), by the names its error message gives them, else a list in the
#                 help text: "local (default), dev or test". A value that is split at commas is a
#                 comma list
#   descriptions  the help text's lines: "  -e, --env <name>   the environment", here or in a
#                 Usage.cs / Help.cs next to the source (an edit of only that file shows in a new shell)
#
#   _cs_arg_sources <project dir>   reply = the files of the project that hold its parser
#   _cs_comma_values <value>...     a comma list of these
#   _cs_strings <Name> <description> <source>...        the strings of a list in the sources,
#                                   Name = { "a", "b" }, or of every Name = "a"
#   _cs_comma_strings <Name> <description> <source>...  a comma list of them

_cs_arg_sources() {
    local file
    local -a found=()
    for file in $1/{,Cli/,src/}(ArgParser|ArgsParser|CliOptions|CommandLine|Options)*.cs(N.); do
        [[ "$(<$file)" == *\"-[-a-z]* ]] && found+=($file)
    done
    (( $#found )) || found=($1/{,src/}(Program|Main).cs(N.))
    reply=($found)
}

_cs_comma_values() {
    _runner_comma_list values value ${^@}:
}

_cs_strings_read() {
    local name=$1 file text
    shift
    reply=()
    for file in "$@"; do
        text=$(<$file)
        reply+=("${(@f)$(print -r -- "$text" | python3 -I -S -c '
import re, sys
name, text = re.escape(sys.argv[1]), sys.stdin.read()
for body in re.findall(r"\b" + name + r"\s*(?:\{[^}]*\}\s*)?=\s*(?:new[^{;]*)?[{\[]([^}\]]*)[}\]]", text):
    print(*re.findall(r"\"([^\"]+)\"", body), sep="\n")
print(*re.findall(r"\b" + name + r"\s*=\s*\"([^\"]+)\"", text), sep="\n")
' $name 2>/dev/null)}")
    done
    reply=(${(u)reply:#})
}

_cs_strings() {
    local -a reply
    local name=$1 descr=$2
    shift 2
    (( $# )) || return 1
    custom_completion_cached "cs strings $name $1" "$@" -- _cs_strings_read $name "$@"
    _wanted strings expl $descr compadd -a reply
}

_cs_comma_strings() {
    local -a reply
    local name=$1 descr=$2
    shift 2
    (( $# )) || return 1
    custom_completion_cached "cs strings $name $1" "$@" -- _cs_strings_read $name "$@"
    _runner_comma_list strings $descr ${^reply//:/\\:}:
}

_cs_argparse() {
    _py_argparse -r _cs_argparse_read "$@"
}

# reply = the lines _py_argparse_read makes
_cs_argparse_read() {
    reply=("${(@f)$(python3 -I -S - "$1" 2>/dev/null <<'PY'
import glob, os, re, sys

path = sys.argv[1]
text = open(path, encoding="utf-8-sig", errors="replace").read()
lines = [line for line in text.split("\n") if not line.lstrip().startswith("//")]
code = "\n".join(lines)

NAME = r"-{1,2}[A-Za-z][\w-]*"
OPTION_STRING = re.compile(r'"(' + NAME + r')"')
CASE = re.compile(r'^(\s*)case\s+"')
CASE_LABEL = re.compile(r'(?:\bcase|\bor)\s+"([^"]*)"')
TEST = re.compile(r'(?:==|\bis|\bor)\s+"-|\.Equals\([^)]*"-|\.Contains\("-')
VALUE = re.compile(r"\b(?:Next\w*|Value|Require\w*|Take\w*|\w+Value)\s*\(|\+\+\s*i\b|\bi\s*\+\+|args\[\s*i\s*\+\s*1")
ARM = re.compile(r'^\s*"([^"]+)"(?:\s+or\s+"[^"]+")*\s*=>')
HELP = re.compile(
    r"^\s*(?:[a-z]+, )?(" + NAME + r"(?:(?:, *| *\| *|/| )-{1,2}[\w?-]+)*)"
    r"(?:[ =](<[^>]+>|\[[^\]]+\]|[A-Z][A-Z_]+))?\s+(\S.*)$")
WORD = r"[a-z][\w-]*(?: \(default[^)]*\))?"
WORD_LIST = re.compile(WORD + r"(?:(?:, or |, | or |\|)" + WORD + r"(?![\w-])(?! (?!or )\w)){2,}")
EXPECTED = re.compile(r"\((?:expected )?([a-z][\w-]*(?:(?:, or |, | or )[a-z][\w-]*)+)\)")
DIRS = re.compile(r"(^|[-_ ])(dirs?|directory|folder|root)$", re.I)
FILES = re.compile(r"(^|[-_ ])(files?|paths?|out|output|log|config|csv|json|report|data)$", re.I)
inline = bool(re.search(r"IndexOf\('='\)|Split\('='", code))

help_lines = list(lines)
for other in glob.glob(os.path.join(glob.escape(os.path.dirname(path)), "*.cs")):
    if re.match(r"(Usage|Help)", os.path.basename(other)):
        help_lines += open(other, encoding="utf-8-sig", errors="replace").read().split("\n")
helps = {}
for line in help_lines:
    texts = [t.replace('\\"', '"') for t in re.findall(r'"((?:[^"\\]|\\.)*)"', line) if t.startswith("  ")]
    if re.match(r"\s*-{1,2}[A-Za-z]", line):
        texts.append(line)
    for part in (p for t in texts for p in t.split("\\n")):
        found = HELP.match(part)
        if found:
            for name in re.findall(NAME, found.group(1)):
                helps.setdefault(name, (found.group(2) or "", re.sub(r"\{[^}]*\}", "...", found.group(3)).strip()))


def indent(line):
    return len(line) - len(line.lstrip())


def block_after(start, depth):
    """The lines of a case or a function: up to the next one at its depth, or less deep code."""
    block = []
    for line in lines[start:]:
        if line.strip() and (indent(line) < depth or indent(line) == depth and re.match(r"\s*(case|default)\b", line)):
            break
        block.append(line)
    return block


def switch_values(block):
    """The labels of the cases or arms in the block that its error message names, else the first of
    every group: the others are aliases."""
    values, labelled, open_group = [], set(), False
    for line in block:
        labels = CASE_LABEL.findall(line) if CASE.match(line) else []
        labelled.update(labels)
        if labels:
            if not open_group:
                values.append(labels[0])
            open_group = line.rstrip().endswith(":")
            continue
        open_group = False
        arm = ARM.match(line)
        if arm:
            values.append(arm.group(1))
            labelled.update(re.findall(r'"([^"]+)"', line.split("=>")[0]))
        listed = re.search(r'is not \(("[^"]+"(?: or "[^"]+")+)\)', line)
        if listed:
            values += re.findall(r'"([^"]+)"', listed.group(1))
    for names in EXPECTED.findall("\n".join(block)):
        names = re.split(r", or |, | or ", names)
        if set(names) <= labelled:
            values = names
    return [v for v in dict.fromkeys(values) if re.fullmatch(r"[\w.-]+", v) and not v.startswith("-")]


def is_comma_list(block):
    """The value is split at commas, here or in a function it is given to."""
    text = "\n".join(block)
    called = set(re.findall(r"\b([A-Z]\w+)\(", text))
    for at, line in enumerate(lines):
        found = re.match(r"\s*(?:(?:private|public|internal|static)\s+)+[\w<>?\[\], ]+\s(\w+)\(", line)
        if found and found.group(1) in called:
            for inner in lines[at + 1:]:
                if inner.strip() and indent(inner) <= indent(line) and inner.strip() != "{":
                    break
                text += "\n" + inner
    return bool(re.search(r"\.Split\((?:','|new\[\] \{ ',')", text))


def values_of(block):
    values = switch_values(block)
    for called in [] if values else re.findall(r"\b([A-Z]\w+)\(", "\n".join(block)):
        for at, line in enumerate(lines):
            if re.match(r"\s*(?:(?:private|public|internal|static)\s+)+[\w<>?\[\], ]+\s" + called + r"\(", line):
                body = []
                for inner in lines[at + 1:]:
                    if inner.strip() and indent(inner) <= indent(line) and inner.strip() != "{":
                        break
                    body.append(inner)
                values += switch_values(body)
        if values:
            break
    return values


options = []
seen = set()


def add(names, block, takes_value, default=""):
    names = [n for n in names if n not in seen]
    if not names:
        return
    seen.update(names)
    label, about = next((helps[n] for n in names if n in helps), ("", ""))
    if not takes_value and not any(VALUE.search(line) for line in block):
        options.append(("o", names, "-", "", "", "", about))
        return
    label = label.strip("<>[]").lower() or names[-1].lstrip("-")
    values = values_of(block)
    if not values:
        listed = WORD_LIST.search(about)
        if listed:
            values = re.findall(r"(?:^|, or |, | or |\|)([a-z][\w-]*)", re.sub(r" \(default[^)]*\)", "", listed.group(0)))
    number = re.search(r"default:? (\d[\d.]*\d|\d)(?![\w-])", about)
    if not values and (default or number):
        values = [default or number.group(1)]
    values = " ".join(dict.fromkeys(values))
    action = values and ("_cs_comma_values " + values if is_comma_list(block) else "(" + values + ")")
    if not action:
        kinds = [n.lstrip("-") for n in names] + [label]
        action = "_files -/" if any(map(DIRS.search, kinds)) else "_files" if any(map(FILES.search, kinds)) else ""
    repeat = "*" if any(re.search(r"\.Add(Range)?\(|AddList\(", line) for line in block) else ""
    options.append(("o", names, "1", repeat, label, action, about))


at = 0
while at < len(lines):
    line = lines[at]
    at += 1
    labels = CASE_LABEL.findall(line) if CASE.match(line) else []
    if any(re.fullmatch(NAME, label) for label in labels):
        depth = indent(line)
        while at < len(lines) and line.rstrip().endswith(":") and CASE.match(lines[at]) and indent(lines[at]) == depth:
            line = lines[at]
            labels += CASE_LABEL.findall(line)
            at += 1
        rest = re.sub(r'^\s*case\s+"[^"]*"(\s+or\s+"[^"]*")*\s*:', "", line)
        add([label for label in labels if re.fullmatch(NAME, label)], [rest] + block_after(at, depth), False)
    elif TEST.search(line):
        names = OPTION_STRING.findall(line)
        block = [line]
        for following in lines[at:at + 8]:
            if TEST.search(following) and not block[-1].rstrip().endswith("||"):
                break
            if TEST.search(following):
                names += OPTION_STRING.findall(following)
            block.append(following)
        add(names, [block[0]] if "Contains(" in line or ".Any(" in line else block, False)
    else:
        for called, name, default in re.findall(r'\b(\w+)\(args, "(' + NAME + r')"(?:, ([\w.]+))?', line):
            add([name], [], not re.match(r"Has|Is|Contains|Flag", called), default.replace("_", "").strip('"'))
        for name in re.findall(r'!= "(' + NAME + r')"\)\.Skip\(1\)', line):
            add([name], [], True)

for kind, names, value, repeat, label, action, about in options:
    fields = [kind, " ".join(names), value, repeat, label, action, about[:110], "" if inline else "n"]
    print("\x1f".join(fields))
PY
)}")
}
