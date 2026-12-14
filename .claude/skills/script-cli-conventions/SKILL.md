---
name: script-cli-conventions
description: "Use when writing a script or CLI tool that takes arguments (python, ps1, bash, ...): add a commented usage-examples block, a debug option that prints an equivalent shell command (ps1 on Windows, bash on Linux) reproducing the run instead of executing it, case-insensitive/recursive style options, and accept a dir/file both as optional positional arg and as a named option."
---

# Script / CLI argument conventions

Use when creating a script or small CLI tool that accepts arguments, in any language
(python, ps1, bash, ...).

Do **not** apply this skill when translating an existing project from one language to another,
unless the user asks for it.

## Usage examples block

If the script accepts different args, add a commented section near the top with usage examples,
each with a short label. Python example:

```python
"""
Usage examples:
whole repo (cwd), restore:
python restore_ws_only.py

dry run, restore nothing:
python restore_ws_only.py -n

limit to a subtree:
python restore_ws_only.py wow_client/metadata

looser ws rules, verbose:
python restore_ws_only.py -n -v --level space

compare/restore from HEAD:
python restore_ws_only.py --source HEAD
"""
```

Use the same shape in other languages, in that language's comment/help style (a leading `#`
comment block for ps1/bash, etc.).

## Debug / print-the-command option

For scripts whose real work can be expressed as a shell command, add a debug option
(`--show-cmd`, `-ShowCmd`, ...) that **prints that command instead of running it**, so the user
can copy it into a terminal.

What to print:

- A command **for the shell of the platform the script runs on** - PowerShell on Windows, bash
  on Linux/macOS. Detect it (`os.name`, `$IsWindows`, `uname`, ...) and, when both are useful,
  add an option to force one (`--cmd-shell powershell|bash`).
- A command that **reproduces this run** - every option that was given must be reflected in it
  (filters, depth, sort order, output file, ...), so running it gives the same result as running
  the script without the debug flag. Emit only the parts the selected options actually need.
- Never just echo the script's own invocation back (`python count_lines.py . --depth 2`) - that
  tells the user nothing they did not type.

If the script wraps an external tool (ffmpeg, git, robocopy, ...), this is that tool's command
line with the options filled in. If the script does the work itself, print the shell equivalent -
a `Get-ChildItem | ...` pipeline or a `find ... | awk ...` one-liner producing the same output -
even when that takes more than a couple of lines. Start it with a comment line holding the
original script invocation, so the printed command says where it came from.

## Common options

If applicable, add options for:

- case sensitive / case insensitive - default to **case insensitive** unless explicitly told
  otherwise or unless case insensitivity makes no sense for that operation
- recursive / non-recursive
- any other option that is obviously appropriate for the task

All options should have sensible defaults but be overridable via args.

## Path arguments

If the script takes a dir or file as argument, and it makes sense for the goal, allow it both
as an **optional positional first arg** and as a named option (`--path`, `-Path`, ...).

## Related

- `script-colored-prints` - colored output helpers for the same scripts.
- `confirmation-prompt` - if the script asks the user to confirm something.

## Examples how to apply

User prompt examples that should use this skill:

```text
Write a python script that searches a folder for a pattern and rewrites the matches.
```

```text
Create a ps1 script that wraps this ffmpeg command with a few options.
```

```text
Make a bash script that runs the test suite for a given subdirectory.
```

Expected application:

- Add the commented usage-examples block with short labels.
- Add a debug option that prints the equivalent shell command (ps1 on Windows, bash on Linux),
  built from the options given, instead of executing it.
- Default to case insensitive; expose recursion and other obvious switches.
- Accept a dir/file as first positional arg as well as via a named option.
