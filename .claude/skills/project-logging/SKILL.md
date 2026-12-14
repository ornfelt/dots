---
name: project-logging
description: "Use when creating a project (several files, not a single standalone script) and logging is useful for it. Adds a Log module modelled on the existing reference implementations bundled with this skill (C, C#, Java, Go, Python, Rust)."
---

# Project logging

Use when the user asks for a **project** - something spanning several files - and logging is
useful for it. For a single standalone script, prefer `script-colored-prints` instead.

Do **not** apply this skill when translating an existing project from one language to another,
unless the user asks for it. In a port, the source project decides whether logging exists and
what it looks like.

## Reference implementations

Mirror the existing logging setup instead of inventing a new one. The reference files live in
this skill's `references/` directory:

| Language | Reference files |
| --- | --- |
| C | `references/c/log.h`, `references/c/log.c` |
| C# | `references/csharp/Log.cs` |
| Java | `references/java/Log.java` |
| Go | `references/go/log.go`, `log_colorlevel.go`, `log_colorline.go`, `log_winansi_off.go`, `log_winansi_windows.go` |
| Python | `references/python/log.py` |
| Rust | `references/rust/log.rs` |

Read the reference for the target language before writing the project's logging code, and keep
the same log levels, formatting, and colour handling.

If the project is written in a language **not** listed above, use `references/csharp/Log.cs` as
the model and replicate it as closely as the target language allows.

## Keeping the references in sync

The reference files are copies. `{code_root_dir}/dev/x/gfx/sync_log_templates.py` re-copies them
from their original locations into this installed skill (`~/.claude/skills/project-logging/references`)
- run it after editing any of the originals, then sync `~/.claude` back into the dotfiles repos
(`up.ps1` on Windows, `up.sh` / `update_dots.sh` on Linux).

## Examples how to apply

User prompt examples that should use this skill:

```text
Create a small C# tool project that parses these files and reports what it found.
```

```text
Set up a new Go project for the exporter - it should log what it does.
```

```text
Add logging to this Rust project.
```

Expected application:

- Add a `Log` module in the same shape as the reference for that language.
- Reuse the reference's levels, prefixes, and colour handling rather than a new scheme.
- For an unlisted language, port `Log.cs` into that language.
