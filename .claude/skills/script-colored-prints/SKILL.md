---
name: script-colored-prints
description: "use when creating a ps1, bash or python script: The script should use colored prints for informative prints, summaries and similar output."
---

# use when creating a ps1, bash or python script

use when creating a ps1, bash or python script:
The script should use colored prints for informative prints, summaries and similar output.

Do not apply this skill when translating an existing project from one language to another,
unless the user asks for it.

Use something like this for ps1:

```powershell
function Write-Ok     ([string]$m) { Write-Host $m -ForegroundColor Green }
function Write-Err    ([string]$m) { Write-Host $m -ForegroundColor Red }
function Write-Warn   ([string]$m) { Write-Host $m -ForegroundColor DarkYellow }
function Write-Info   ([string]$m) { Write-Host $m -ForegroundColor Cyan }
function Write-InfoAlt([string]$m) { Write-Host $m -ForegroundColor Magenta }
```

Use something like this for bash:

```bash
PRESET="${1:-}"
RESET='\033[0m'
RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
CYAN='\033[36m'
MAGENTA='\033[35m'
DARKGRAY='\033[90m'

write_ok()      { echo -e "${GREEN}${1}${RESET}"; }
write_err()     { echo -e "${RED}${1}${RESET}"; }
write_warn()    { echo -e "${YELLOW}${1}${RESET}"; }
write_info()    { echo -e "${CYAN}${1}${RESET}"; }
write_info_alt(){ echo -e "${MAGENTA}${1}${RESET}"; }
```

Use something like this for python:

```python
# ── ANSI colors ─────────────────────────────────────────────────────────────
RED = "\033[31m"
GREEN = "\033[32m"
YELLOW = "\033[33m"
BLUE = "\033[34m"
CYAN = "\033[36m"
ORANGE = "\033[38;5;208m"
DIM = "\033[2m"
BOLD = "\033[1m"
RESET = "\033[0m"


def _enable_windows_ansi() -> bool:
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
```

Call `_enable_windows_ansi()` once at startup so the codes render in cmd/PowerShell.

## Related

Argument handling for the same scripts - usage-examples block, debug option that prints the
command instead of running it, case-insensitive/recursive options, positional-or-named path
arg, defaults overridable via args - lives in the `script-cli-conventions` skill.

## Examples how to apply

User prompt examples that should use this skill:

```text
Create a PowerShell script that searches files for a string and replaces it.
```

```text
Create a bash script that finds empty directories under a target folder.
```

```text
Write a ps1 script that runs git commands across repos, but let me preview the command first.
```

```text
Write a python script that reports what it changed and prints a summary at the end.
```

Expected application:

- Include the colored print helpers near the top of the script.
- In python, enable Windows ANSI support once at startup.
- Add args with defaults and make them overridable.
- If the script takes a dir/file, support both an optional positional arg and a named option.
- If the script wraps a simple command, add a debug option that prints the command instead of running it.
