# The args of bash scripts, read from their source as _py_argparse (_pyargs.zsh) reads a python
# script's: the source is parsed, never run, and kept until the file changes, so new options need no
# edit of a completion file.
#
#   _sh_argparse [-f <source>] [-a <spec>]... [<option or positional>=<action>]...
#
# What it finds in the source:
#   options       the cases of the loop over the args (while [[ $# -gt 0 ]]; do case "$1" in .. or
#                 for arg in "$@"; do case "$arg" in ..), or getopts' letters
#   a value       the case reads $2 (the next word only), or is --x=*
#   its values    the labels of a later case "$VAR" in .. on the variable the value goes to, else a list
#                 in the help text (a, b or c), else files or dirs by the names or by what the script
#                 does with them ([ -d "$x" ], "$x/..."). An option whose help says <list> or comma
#                 separated takes several
#   positionals   the variables that the loop's last cases give $1 to, named as in the help text
#                 ([name]   the text); one that an option sets too takes its values. An action is given
#                 by the variable in lower case or by that name: _sh_argparse 'class=(sor bar)'
#   descriptions  the help text's lines: "  -e, --env <name>   the environment"
#
# An _arguments action given here wins. Not for subcommands with options of their own.

_sh_argparse() {
    _py_argparse -r _sh_argparse_read "$@"
}

# reply = the lines _py_argparse_read makes
_sh_argparse_read() {
    reply=("${(@f)$(python3 -I -S - "$1" 2>/dev/null <<'PY'
import re, signal, sys

signal.alarm(2)  # no script may hold up a Tab

text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
lines = text.split("\n")
NAME = r"--?[A-Za-z0-9][\w-]*"
HELP = re.compile(
    r"^[^\w-]*(" + NAME + r"(?:(?:, *| *\| *|/| )" + NAME + r")*)"
    r"(?:[ =](<[^>]+>|\[[^\]]+\]|[A-Z][A-Z_:]+))?(?:\s{2,}|\t+| +[-:] +)(\S.*)$")
POSITIONAL_HELP = re.compile(r"^\s*[\[<]([A-Za-z][\w :-]*)[\]>](?:\.\.\.)?\s{2,}(\S.*)$")
ARM = re.compile(r"""^\s*\(?((?:"[^"]*"|'[^']*'|[^\s()"'#;|])+(?:\s*\|\s*(?:"[^"]*"|'[^']*'|[^\s()"'#;|])+)*)\)(.*)$""")
WORD = r"[a-z][\w-]*(?: \(default[^)]*\))?"
NEXT = WORD + r"(?![\w-])(?! (?!or )\w)"
WORD_LIST = re.compile(WORD + r"(?:(?:(?:, |\|)" + NEXT + r")*(?:,? or |\|)|, " + NEXT + r", )" + NEXT + r"(?:, " + NEXT + r")*")
DIRS = re.compile(r"(^|[-_ ])(dirs?|directory|folder|root)$", re.I)
FILES = re.compile(r"(^|[-_ ])(files?|paths?|out|output|log|config|csv|json|exe)$", re.I)


def case_arms(start):
    """The (labels, body) pairs of the case whose `in` is on the line, and the line after its esac."""
    arms, labels, body, depth, at = [], None, [], 0, start + 1
    first = re.sub(r"^.*?\bcase\b.*?\bin\b", "", lines[start], count=1)
    pending = [first] if first.strip() else []
    while at < len(lines) or pending:
        if pending:
            line = pending.pop()
        else:
            line = lines[at]
            at += 1
        bare = re.sub(r"(^|\s)#.*$", "", line)
        if labels is None:
            if re.match(r"\s*esac\b", bare):
                return arms, at
            found = ARM.match(bare)
            if not found:
                continue
            labels = [part.strip().strip("\"'") for part in found.group(1).split("|")]
            body, bare = [], found.group(2)
        depth += len(re.findall(r"(?:^|[\s;])case\s", bare)) - len(re.findall(r"(?:^|[\s;])esac\b", bare))
        body.append(bare)
        if depth <= 0 and (re.search(r";;&?\s*$", bare) or re.search(r";;\s*esac", bare)):
            arms.append((labels, "\n".join(body)))
            labels, depth = None, 0
            if re.search(r"\besac\b", bare):
                return arms, at
        elif depth < 0:
            arms.append((labels, "\n".join(body)))
            return arms, at
    return arms, at


# the help texts, with the lines that go on with them
helps, positional_helps = {}, []
current = None
for line in lines:
    part = re.sub(r"""^\s*(?:echo|printf|print)(?: -e)? +["']|^\s*#""", "", line).replace("\\n", "").rstrip("\"' ")
    found, positional = HELP.match(part), POSITIONAL_HELP.match(part)
    if found:
        current = [found.group(2) or "", found.group(3).strip()]
        for name in re.findall(NAME, found.group(1)):
            helps.setdefault(name, current)
    elif positional:
        current = [positional.group(1), positional.group(2).strip()]
        positional_helps.append(current)
    elif current and re.match(r"\s{12,}\S", part):
        current[1] += " " + part.strip()
    else:
        current = None

# the cases of the loop over the args, and of the later ones by their variable
parser, checks = [], {}
at = 0
while at < len(lines):
    found = re.match(r'^\s*(?:while\b.*\bdo\s+|for\b.*\bdo\s+)?case\s+"?\$\{?(\w+)[^"\s]*"?\s+in\b', lines[at])
    if not found:
        at += 1
        continue
    name, before = found.group(1), "\n".join(lines[max(0, at - 4):at + 1])
    loop = re.search(r"\b(?:while|until)\b.*(?:\$#|\$\{#|\$\{?1)", before) if name == "1" else \
        re.search(r"\bfor\s+" + name + r"\b(?:\s+in\s+\"?\$[@*]|\s*;|\s*$)", before, re.M)
    arms, after = case_arms(at)
    if loop:
        parser += [(labels, body, name) for labels, body in arms]
    elif re.search(r"\bgetopts\s", before):
        parser += [(["-" + label for label in labels if re.fullmatch(r"\w", label)], body, "getopts") for labels, body in arms]
    else:
        checks.setdefault(name, arms)
    at = after
letters = dict(re.findall(r"(\w)(:?)", (re.search(r"""getopts\s+["']?:?([\w:]+)""", text) or [None, ""])[1]))


def checked_values(variable):
    """The plain labels of the case that checks the variable; the first of each group, the others are
    aliases, unless nothing is done with any of them."""
    values = []
    for labels, body in checks.get(variable, []):
        if re.search(r"(?:^|[\s;{])(?:exit|return) [1-9]", body):
            continue
        labels = [label for label in labels if re.fullmatch(r"[A-Za-z0-9][\w.:-]*", label)]
        values += labels if not body.replace(";;", "").strip() else labels[:1]
    return list(dict.fromkeys(values)) if len(values) > 1 else []


def action_of(kinds, about, variable):
    values = checked_values(variable) if variable else []
    if not values:
        listed = WORD_LIST.match(about) or re.search(r"(?<=\()" + WORD_LIST.pattern + r"(?=\))", about)
        if listed:
            values = re.split(r", or |, | or |\|", re.sub(r" \(default[^)]*\)", "", listed.group(0)))
    if values and ("list" in kinds or re.search(r"comma[- ]separated", about)):
        return "_cs_comma_values " + " ".join(values)
    if values:
        return "(" + " ".join(value.replace(":", "\\:") for value in values) + ")"
    used = r"\$(?:%s\b|\{%s\})" % (variable, variable)
    test = r"""(?:\[|\btest|&&|\|\|)\s+(?:!\s+)?-%s\s+"?""" + used
    if any(map(DIRS.search, kinds)) or variable and re.search(test % "d" + r"""|(?:^|[\s"=(])%s"?/""" % used, text, re.M):
        return "_files -/"
    return "_files" if any(map(FILES.search, kinds)) or variable and re.search(test % "[fers]" + r"""\"? """, text) else ""


options, positionals, by_variable, seen = [], [], {}, set()
for labels, body, source in parser:
    names = [label[:-2] if label.endswith("=*") else label for label in labels]
    names = [name for name in dict.fromkeys(names) if re.fullmatch(NAME, name) and name not in seen]
    if any(label.startswith("-") for label in labels):
        if not names:
            continue
        seen.update(names)
        inline = any(label.endswith("=*") for label in labels)
        takes = inline or bool(re.search(r"\$\{?2\b|\$\{2[^\d]|\bshift 2\b", body))
        if source == "getopts":
            takes, inline = letters.get(names[0][1:]) == ":", True
        label, about = next((helps[name] for name in names if name in helps), ("", ""))
        variable = next(iter(re.findall(r"\b(\w+)\+?=\(?\"?(?:\$\{\w+:\+[^}]*\})?\$\{?(?:2|OPTARG|1#)", body)), "")
        if not takes:
            options.append(["o", names, "-", "", "", "", about, ""])
            continue
        label = label.strip("<>[]").lower() or names[-1].lstrip("-")
        action = action_of([name.lstrip("-") for name in names] + [label], about, variable)
        repeat = "*" if re.search(r"\w\+=|:\+\$", body) else ""
        options.append(["o", names, "1", repeat, label, action, about, "" if inline else "n"])
        if variable:
            by_variable[variable] = options[-1]
    elif not re.search(r"(?:^|[\s;{])(?:exit|return) [1-9]", re.sub(r"\bif\b.*?\bfi\b", "", body, flags=re.S)):
        given = "1" if source == "1" else source
        for variable in re.findall(r"\b(\w+)\+?=\(?\"?(?:\$\{\w+:\+[^}]*\})?\$\{?" + given + r"\b[^%#]", body):
            if variable not in [p[0] for p in positionals]:
                positionals.append((variable, bool(re.search(r"\+=|:\+\$", body))))

for at, (variable, several) in enumerate(positionals):
    label, about = positional_helps[at] if at < len(positional_helps) else (variable.lower(), "")
    option = by_variable.get(variable)
    action = option[5] if option else action_of([label, variable.lower()], about, variable)
    names = dict.fromkeys([variable.lower(), re.split(r"[ :]", label)[0].lower()])
    options.append(["p", names, "+" if several else "1", "", label, action, about, ""])

for kind, names, value, repeat, label, action, about, inline in options:
    print("\x1f".join([kind, " ".join(names), value, repeat, label, action, about[:110], inline]))
PY
)}")
}
