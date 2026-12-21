#!/usr/bin/env python3
"""Findings files in {my_notes_path}/mds/findings.

    findings.py dir                        print the findings folder
    findings.py find [KEYWORD ...]         rank existing findings files by keyword
                                           (no keywords: list all, newest first)
    findings.py new NAME --title TITLE     create NAME.md from findings_template.md
    findings.py check FILE [FILE ...]      scan for personal data, secrets, home paths

The folder is --dir, else env FINDINGS_DIR, else {my_notes_path}/mds/findings.
NAME becomes a lower-case snake_case file name. `find` is case insensitive and
recursive unless --case-sensitive / --no-recursive. `check` exits 1 when it
finds an error (personal or organisation numbers, IBANs, secrets) and 0 when
there are only warnings (e-mail addresses, card-like numbers, bare 10-digit
numbers that could be personal numbers, home directory paths). A line
containing `findings-ok` is skipped. `check` also flags the values of
secret-looking env vars (GITHUB_TOKEN, ...), read here and never printed.
--show-cmd prints the equivalent shell command (bash, or PowerShell on
Windows; --cmd-shell forces one) instead of running it, for `dir` and `new`.
--dir, --show-cmd and --cmd-shell go before or after the subcommand.

Usage examples:
print the findings folder:
python3 findings.py dir

list all findings files, newest first:
python3 findings.py find

rank files by topic keywords:
python3 findings.py find keychron space chatter

match keywords case-sensitively, top level only, in another folder:
python3 findings.py --dir /tmp/findings find QMK --case-sensitive --no-recursive

create a findings file from the template:
python3 findings.py new keychron_k8_pro_qmk_firmware --title "Keychron K8 Pro QMK firmware fork"

print the shell command that would create it, instead of creating it:
python3 findings.py --show-cmd new keychron_k8_pro_qmk_firmware --title "Keychron K8 Pro QMK firmware fork"

scan a file for personal data, secrets and home paths:
python3 findings.py check ~/Documents/my_notes/mds/findings/keychron_k8_pro_qmk_firmware.md
"""
import argparse
import datetime as dt
import os
import re
import sys
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parents[1]
TEMPLATE = SKILL_DIR / "findings_template.md"
FINDINGS_SUBDIR = ("mds", "findings")
FINDINGS_EXT = ".md"
TITLE_MARK, DATE_MARK = "{{title}}", "{{date}}"
SHELL_BASH, SHELL_PWSH = "bash", "powershell"

# ── ANSI colors ─────────────────────────────────────────────────────────────
RED = "\033[31m"
GREEN = "\033[32m"
YELLOW = "\033[33m"
CYAN = "\033[36m"
DIM = "\033[2m"
RESET = "\033[0m"


def _enable_windows_ansi():
    """Turn on virtual terminal processing so ANSI codes work in cmd/PowerShell."""
    if os.name != "nt":
        return True
    try:
        import ctypes

        kernel32 = ctypes.windll.kernel32
        handle = kernel32.GetStdHandle(-11)  # STD_OUTPUT_HANDLE
        mode = ctypes.c_uint32()
        if not kernel32.GetConsoleMode(handle, ctypes.byref(mode)):
            return False
        return bool(kernel32.SetConsoleMode(handle, mode.value | 0x4))
    except Exception:
        return False


def color(text, code):
    """Colors only on a terminal, so piped output (e.g. read by an agent) stays plain."""
    return f"{code}{text}{RESET}" if sys.stdout.isatty() else str(text)


def findings_dir(given):
    if given:
        return Path(given).expanduser()
    if os.environ.get("FINDINGS_DIR"):
        return Path(os.environ["FINDINGS_DIR"]).expanduser()
    notes = os.environ.get("my_notes_path")
    if not notes:
        raise SystemExit(color("my_notes_path is not set; pass --dir <findings folder>", RED))
    return Path(notes).expanduser().joinpath(*FINDINGS_SUBDIR)


def read(path):
    return path.read_text(encoding="utf-8", errors="replace")


def title_of(text):
    for line in text.splitlines():
        if line.startswith("# "):
            return line[2:].strip()
    return ""


# ---------------------------------------------------------------- show-cmd

def bash_quote(s):
    return "'" + str(s).replace("'", "'\\''") + "'"


def pwsh_quote(s):
    return "'" + str(s).replace("'", "''") + "'"


def show_cmd(shell, invocation, lines):
    print(color(f"# {invocation}", DIM))
    for line in lines[shell]:
        print(line)
    return 0


# ---------------------------------------------------------------- find / new

def cmd_find(folder, keywords, top, case_sensitive, recursive):
    pattern = f"*{FINDINGS_EXT}"
    if folder.is_dir():
        files = sorted(folder.rglob(pattern) if recursive else folder.glob(pattern))
    else:
        files = []
    if not files:
        print(color(f"No findings files in {folder}", YELLOW))
        return 0
    fold = (lambda s: s) if case_sensitive else str.lower
    words = [fold(w) for k in keywords for w in re.split(r"[\s_\-/]+", k) if w]
    rows = []
    for f in files:
        text = read(f)
        title = title_of(text)
        name, body, head = fold(f.stem), fold(text), fold(title)
        score = 0
        for w in words:
            score += 3 * (w in name) + 2 * (w in head) + (w in body)
        mtime = dt.datetime.fromtimestamp(f.stat().st_mtime)
        rows.append((score, mtime, f, title))
    if words:
        rows = [r for r in rows if r[0] > 0]
        rows.sort(key=lambda r: (-r[0], -r[1].timestamp()))
    else:
        rows.sort(key=lambda r: -r[1].timestamp())
    if not rows:
        print(color(f"No findings file matches: {' '.join(keywords)}", YELLOW))
        return 0
    for score, mtime, f, title in rows[:top]:
        rel = f.relative_to(folder).as_posix()
        print(f"{color(f'{score:3d}', GREEN)}  {mtime:%Y-%m-%d}  {color(rel, CYAN)}  - {title}")
    return 0


def slug(name):
    name = name.strip()
    if name.lower().endswith(FINDINGS_EXT):
        name = name[:-len(FINDINGS_EXT)]
    s = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")
    if not s:
        raise SystemExit(color("NAME must contain letters or digits", RED))
    return s


def cmd_new(folder, name, title, force, shell=None):
    path = folder / f"{slug(name)}{FINDINGS_EXT}"
    date = dt.date.today().isoformat()
    title = title.strip()
    if shell:
        sed_title = re.sub(r"([|&\\])", r"\\\1", title)
        write = (f"sed -e {bash_quote(f's|{TITLE_MARK}|{sed_title}|')} -e {bash_quote(f's|{DATE_MARK}|{date}|g')} "
                 f"{bash_quote(TEMPLATE)} > {bash_quote(path)}")
        guard = "" if force else f"[ -e {bash_quote(path)} ] && echo 'already exists' || "
        # WriteAllText: UTF-8 without BOM on Windows PowerShell 5.1 too (Set-Content writes ANSI there)
        pwsh_write = (f"[IO.File]::WriteAllText({pwsh_quote(path)}, (Get-Content -Raw -Encoding UTF8 {pwsh_quote(TEMPLATE)})"
                      f".Replace({pwsh_quote(TITLE_MARK)}, {pwsh_quote(title)}).Replace({pwsh_quote(DATE_MARK)}, {pwsh_quote(date)}))")
        pwsh_guard = "" if force else f"if (Test-Path {pwsh_quote(path)}) {{ 'already exists' }} else {{ "
        lines = {
            SHELL_BASH: [f"mkdir -p {bash_quote(folder)} && {guard}{write}"],
            SHELL_PWSH: [f"New-Item -ItemType Directory -Force {pwsh_quote(folder)} | Out-Null",
                         f"{pwsh_guard}{pwsh_write}{'' if force else ' }'}"],
        }
        return show_cmd(shell, f"findings.py new {name} --title {title!r}", lines)
    if path.exists() and not force:
        raise SystemExit(color(f"{path} already exists; update it instead (or pass --force)", RED))
    text = read(TEMPLATE).replace(TITLE_MARK, title).replace(DATE_MARK, date)
    folder.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print(color(str(path), GREEN))
    return 0


# --------------------------------------------------------------------- check

def luhn_ok(digits):
    total = 0
    for i, ch in enumerate(reversed(digits)):
        v = int(ch) * (2 if i % 2 else 1)
        total += v - 9 if v > 9 else v
    return total % 10 == 0


def valid_ddmmyy(dd, mm, yy, day_offsets=(0,), month_offsets=(0,)):
    for do in day_offsets:
        for mo in month_offsets:
            d, m = dd - do, mm - mo
            if 1 <= m <= 12 and 1 <= d <= 31:
                return True
    return False


SE_RE = re.compile(r"(?<![\w.,])((?:19|20)?)(\d{2})(\d{2})(\d{2})([-+]?)(\d{4})(?![\w,])")
NO_RE = re.compile(r"(?<![\w.,])(\d{11})(?![\w,])")
FI_RE = re.compile(r"(?<![\w.,])(\d{2})(\d{2})(\d{2})([-+A-FU-Y])(\d{3})([0-9A-Y])(?![\w])")
IBAN_RE = re.compile(r"\b([A-Z]{2}\d{2}[A-Z0-9]{11,30})\b")
CARD_RE = re.compile(r"(?<![\w.,-])((?:\d[ -]?){12,18}\d)(?![\w,-])")
EMAIL_RE = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
SECRET_RE = re.compile(
    r"(?i)(?=\b(password|passwd|pwd|secret|client_secret|api[_-]?key|access[_-]?token|"
    r"token|accountkey|sharedaccesskey|pat)\b\s*([=:])\s*([\"']?)([^\s\"';,)=:]{4,}))")
URL_CRED_RE = re.compile(r"(?i)\b[a-z][a-z0-9+.-]*://[^/\s:@]+:([^/\s@]+)@")
TOKEN_RE = re.compile(
    r"(Bearer\s+[A-Za-z0-9._~+/-]{20,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{22,}|AKIA[0-9A-Z]{16}|"
    r"-----BEGIN [A-Z ]*PRIVATE KEY-----)")
HOME_RE = re.compile(r"(?i)(\b[A-Z]:[\\/]Users[\\/](?!<)[^\\/\s`'\"]+|/home/(?!<)[^/\s`'\"]+|/Users/(?!<)[^/\s`'\"]+)")
PLACEHOLDER_START = tuple("<{$%*@:?[(") + ("xxx", "XXX", "***", "redacted", "REDACTED", "env:")
FI_CHECK = "0123456789ABCDEFHJKLMNPRSTUVWXY"


def mask(s):
    keep = s[:2]
    return keep + re.sub(r"[0-9A-Za-z]", "X", s[2:])


def se_hits(line):
    for m in SE_RE.finditer(line):
        century, yy, mm, dd, sep, last4 = m.groups()
        if not valid_ddmmyy(int(dd), int(mm), int(yy), day_offsets=(0, 60)):
            continue
        if not luhn_ok(yy + mm + dd + last4):
            continue
        strong = bool(century) or bool(sep)
        yield ("error" if strong else "warn"), "Swedish personal/organisation number", m.group(0)


def no_hits(line):
    w1 = [3, 7, 6, 1, 8, 9, 4, 5, 2]
    w2 = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2]
    for m in NO_RE.finditer(line):
        s = m.group(1)
        d = [int(c) for c in s]
        if not valid_ddmmyy(int(s[0:2]), int(s[2:4]), int(s[4:6]),
                            day_offsets=(0, 40), month_offsets=(0, 40, 80)):
            continue
        k1 = 11 - sum(a * b for a, b in zip(w1, d[:9])) % 11
        k1 = 0 if k1 == 11 else k1
        k2 = 11 - sum(a * b for a, b in zip(w2, d[:10])) % 11
        k2 = 0 if k2 == 11 else k2
        if k1 == d[9] and k2 == d[10]:
            yield "error", "Norwegian national identity number", s


def fi_hits(line):
    for m in FI_RE.finditer(line):
        dd, mm, yy, _sep, nnn, check = m.groups()
        if not valid_ddmmyy(int(dd), int(mm), int(yy)):
            continue
        if FI_CHECK[int(dd + mm + yy + nnn) % 31] == check:
            yield "error", "Finnish personal identity code", m.group(0)


def iban_hits(line):
    for m in IBAN_RE.finditer(line):
        s = m.group(1)
        moved = s[4:] + s[:4]
        num = "".join(str(int(c, 36)) for c in moved)
        if int(num) % 97 == 1:
            yield "error", "IBAN", s


def card_hits(line):
    for m in CARD_RE.finditer(line):
        digits = re.sub(r"\D", "", m.group(1))
        if 13 <= len(digits) <= 19 and digits[0] in "3456" and luhn_ok(digits):
            yield "warn", "card-like number", m.group(1)


def secret_hits(line):
    for m in SECRET_RE.finditer(line):
        sep, quote, value = m.group(2), m.group(3), m.group(4)
        if value.startswith(PLACEHOLDER_START) or set(value) <= set("*xX.-"):
            continue
        # prose such as "token: read from env" has no digit and is short; `=` or a quote is an assignment
        if sep == ":" and not quote and not re.search(r"\d", value) and len(value) < 16:
            continue
        yield "error", f"possible secret ({m.group(1)})", line[m.start():m.end(4)]
    for m in URL_CRED_RE.finditer(line):
        yield "error", "password in a URL", m.group(0)
    for m in TOKEN_RE.finditer(line):
        yield "error", "token or key", m.group(1)


def other_hits(line):
    for m in EMAIL_RE.finditer(URL_CRED_RE.sub("://", line)):  # a URL password is an error, never shown here
        yield "warn", "e-mail address (the user's own is fine, never other people's)", m.group(0)
    for m in HOME_RE.finditer(line):
        yield "warn", "home directory path (write ~, {my_notes_path} or {code_root_dir})", m.group(0)


SECRET_ENV_NAME_RE = re.compile(r"(?i)(TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|ACCESS_?KEY|PRIVATE_?KEY)")
MIN_SECRET_LEN = 8
ENV_VALUE_KIND = "value of env var"


def env_secret_values():
    """Values of secret-looking env vars (GITHUB_TOKEN, ...), read here and never printed."""
    return [(k, v) for k, v in os.environ.items() if SECRET_ENV_NAME_RE.search(k) and len(v) >= MIN_SECRET_LEN]


def env_value_hits(line, secrets):
    for name, value in secrets:
        if value in line:
            yield "error", f"{ENV_VALUE_KIND} {name}", ""


CHECKS = (se_hits, no_hits, fi_hits, iban_hits, card_hits, secret_hits, other_hits)


def cmd_check(files):
    errors = warnings = 0
    secrets = env_secret_values()
    checks = CHECKS + (lambda line: env_value_hits(line, secrets),)
    for name in files:
        path = Path(name).expanduser()
        if not path.is_file():
            print(color(f"{path}: not a file", RED))
            errors += 1
            continue
        for no, line in enumerate(read(path).splitlines(), 1):
            if "findings-ok" in line:
                continue
            for check in checks:
                for level, kind, hit in check(line):
                    if kind.startswith(ENV_VALUE_KIND):
                        shown = "(value not shown)"
                    else:
                        shown = hit if kind.startswith(("e-mail", "home")) else mask(hit)
                    tag = color(level.upper(), RED if level == "error" else YELLOW)
                    print(f"{color(f'{path.name}:{no}:', CYAN)} {tag} {kind}: {shown}")
                    if level == "error":
                        errors += 1
                    else:
                        warnings += 1
    summary = f"{errors} error(s), {warnings} warning(s)"
    print(color(summary, RED if errors else (YELLOW if warnings else GREEN)))
    return 1 if errors else 0


def main():
    _enable_windows_ansi()
    # The common options work before or after the subcommand: SUPPRESS keeps an unused copy from
    # overwriting the one that was given.
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--dir", default=argparse.SUPPRESS, help="findings folder (default: see module doc)")
    common.add_argument("--show-cmd", action="store_true", default=argparse.SUPPRESS,
                        help="print the equivalent shell command instead of running (dir, new)")
    common.add_argument("--cmd-shell", choices=(SHELL_BASH, SHELL_PWSH), type=str.lower, default=argparse.SUPPRESS,
                        help="shell for --show-cmd (default: PowerShell on Windows, else bash)")
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0], parents=[common],
                                 formatter_class=argparse.RawDescriptionHelpFormatter,
                                 epilog=__doc__.split("Usage examples:")[1])
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("dir", parents=[common])
    f = sub.add_parser("find", parents=[common])
    f.add_argument("keywords", nargs="*")
    f.add_argument("--top", type=int, default=10)
    f.add_argument("--case-sensitive", action="store_true")
    f.add_argument("--no-recursive", action="store_true")
    n = sub.add_parser("new", parents=[common])
    n.add_argument("name")
    n.add_argument("--title", required=True)
    n.add_argument("--force", action="store_true")
    c = sub.add_parser("check", parents=[common])
    c.add_argument("files", nargs="+")
    args = ap.parse_args()
    for opt, default in (("dir", None), ("show_cmd", False), ("cmd_shell", None)):
        if not hasattr(args, opt):
            setattr(args, opt, default)

    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    shell = (args.cmd_shell or (SHELL_PWSH if os.name == "nt" else SHELL_BASH)) if args.show_cmd else None
    if shell and args.cmd in ("find", "check"):
        print(color(f"`{args.cmd}` has no shell equivalent (scoring / checksum checks); run it without --show-cmd", YELLOW))
        return 0
    if args.cmd == "check":
        return cmd_check(args.files)
    folder = findings_dir(args.dir)
    if args.cmd == "dir":
        if shell:
            env = {SHELL_BASH: ['echo "${FINDINGS_DIR:-$my_notes_path/' + "/".join(FINDINGS_SUBDIR) + '}"'],
                   SHELL_PWSH: ['if ($env:FINDINGS_DIR) { $env:FINDINGS_DIR } else { Join-Path $env:my_notes_path '
                                + pwsh_quote("\\".join(FINDINGS_SUBDIR)) + ' }']}
            given = {SHELL_BASH: [f"echo {bash_quote(folder)}"], SHELL_PWSH: [pwsh_quote(folder)]}
            return show_cmd(shell, "findings.py dir", given if args.dir else env)
        print(folder)
        return 0
    if args.cmd == "find":
        return cmd_find(folder, args.keywords, args.top, args.case_sensitive, not args.no_recursive)
    return cmd_new(folder, args.name, args.title, args.force, shell)


if __name__ == "__main__":
    sys.exit(main())
