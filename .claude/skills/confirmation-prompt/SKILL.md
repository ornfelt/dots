---
name: confirmation-prompt
description: "Use only when the user asks for a yes/no confirmation in a script or code change: \"yes\" or \"y\" (case insensitive) means go ahead, anything else counts as no."
---

# Yes/no confirmation logic

Apply this **only** when the user asks for a confirmation prompt in a script or a code change.
Do not add confirmation prompts on your own initiative.

Do not apply this skill when translating an existing project from one language to another,
unless the user asks for it.

## Rule

- `yes` or `y`, compared **case insensitively** (and trimmed), means go ahead.
- Anything else - including empty input - is treated as no.

Python:

```python
answer = input("Continue? [y/N] ").strip().lower()
if answer not in ("y", "yes"):
    print("Aborted.")
    return
```

PowerShell:

```powershell
$answer = (Read-Host "Continue? [y/N]").Trim().ToLower()
if ($answer -ne 'y' -and $answer -ne 'yes') {
    Write-Warn "Aborted."
    return
}
```

Bash:

```bash
read -r -p "Continue? [y/N] " answer
answer="$(printf '%s' "$answer" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
if [ "$answer" != "y" ] && [ "$answer" != "yes" ]; then
    write_warn "Aborted."
    exit 1
fi
```

## Examples how to apply

User prompt examples that should use this skill:

```text
Add a confirmation before it deletes the files.
```

```text
Ask me y/n before pushing.
```

Expected application:

- Accept only `y` / `yes` (case insensitive) as approval.
- Treat every other answer, including empty, as no, and abort cleanly.
