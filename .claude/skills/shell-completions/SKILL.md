---
name: shell-completions
description: "Use when a new project builds an executable or is run with dotnet run / cargo run / go run / python / a build script, when a new script (ps1, sh, py) lands in the user's script dirs, when a new alias goes into the PowerShell profile or .zshrc, and when args are added, changed or removed in such a project, script or alias: add or update its tab completion file for PowerShell ({ps_profile_path}/completions/<name>.ps1) and zsh (~/.config/zsh/completions/<name>.zsh) on the shared completion libs, with every arg, OS-specific args per OS, and project paths found by markers and env vars (code_root_dir, my_notes_path, ps_profile_path), never exact paths."
---

# Shell completions (PowerShell + zsh)

The user has custom, script-driven tab completion on Windows (Windows PowerShell 5.1, PSReadLine,
Vi mode) and Linux (zsh, zsh-autosuggestions with the completion strategy). Every project exe,
launcher (`dotnet run`, `cargo run`, `go run`, `python main.py`, a build script), script and
alias of theirs gets **one completion file per project / script, for both shells**, in a
dedicated dir that the profile / .zshrc loads automatically. Use this skill when you:

- create a project that produces an executable, or that is run from source with dotnet / cargo /
  go / python / its build script;
- add a script: `{ps_profile_path}/my_scripts/*.ps1` on Windows, `bin/my_scripts/**` in the
  dotfiles repo (`$HOME/.local/bin/my_scripts/...` installed) on Linux, or a script in
  `{my_notes_path}/scripts/...` that is run by hand;
- add an alias (or a function that takes args) to `{ps_profile_path}/Microsoft.PowerShell_profile.ps1`
  or the dotfiles `.zshrc`;
- add, change, rename or remove an arg, a subcommand or a value list of any of those that has a
  completion file (or should have one: add it then).

It also applies in long skill runs and ports, but only as a final step, and only when the run
added a runnable exe, a launcher or changed CLI args. It writes only to the completion dirs,
never into the project tree.

## Where the files live

| Shell | Live dir (loaded by the shell) | Repo copies to keep the same |
| --- | --- | --- |
| PowerShell | `{ps_profile_path}/completions/*.ps1` (the profile dir is the WindowsPowerShell repo itself) | on Linux that repo is cloned as `{code_root_dir}/dev/x/windows_dots` |
| zsh | `$HOME/.config/zsh/completions/*.zsh` (copied there by the dotfiles `setup.sh`) | dotfiles repo `.config/zsh/completions/` (on Windows the clone `{code_root_dir}/dev/x/dotfiles`) |

On Windows, write the `.ps1` in `{ps_profile_path}/completions` and the `.zsh` in the dotfiles
clone. On Linux, write the `.zsh` in the dotfiles repo, copy it into `$HOME/.config/zsh/completions`,
and write the `.ps1` in the `windows_dots` clone when it exists. Commit both repos (pull first)
whenever the task commits.

Files whose names start with `_` are shared and load first. Every other file is one project or
script:

| File | What it gives |
| --- | --- |
| `_lib.ps1` / `_lib.zsh` | The engine and loader. Its header documents the spec (PowerShell) and the helpers (zsh). **Read it before writing a file.** |
| `_gfx.ps1` / `_gfx.zsh` | gfx's options and values per OS: device (`-x`), window (`-w`), resolution, windowed, no-vsync, fullscreen. Use it for every gfx app. |
| `_wow.ps1` / `_wow.zsh` | WoW locales, map ids, json readers |
| `_runners.ps1` / `_runners.zsh` | The launchers: dotnet run/build (`-c`, `-p:` from the .csproj), cargo run/build (`--features` from Cargo.toml), go run/build (`-tags` from `//go:build`), python `<script>`, a build script whose app args follow `--` |

Existing files to copy the shape from: `wow_cinema` (a positional plus long options and
helpers), `wow` (short getopt with `RequireRoot`, because its exe name `client` is common),
`wow_brawl` (many options, values read from json), `wc_clean_new` (five ports in one file, exes
plus every launcher kind). Put a shared part (one family of apps, a server set, ...) in a new
`_<name>` file instead of repeating it.

## Rules

- **All args.** Read the real arg parser (or the usage text, which can lag behind it) and cover
  every option, subcommand and positional. Each value gets a helper: a fixed list with a short
  description per value, or values read from the project (a dir of movies, a json, a source
  table, the .csproj / Cargo.toml) through the cache helpers. Prefer reading from the project to
  hard-coding when the project has the list, so new entries appear without editing the file.
  Free text and numbers get a few typical values or none. Paths use `'<file>'` / `'<dir>'` (zsh
  `_files`), which hands over to the shell's own file completion.
- **Paths: never exact.**
  - Find a project by `ProjectMarker` files: walking up from the typed exe, the path words on
    the line, then the cwd, so any clone or build dir works.
  - The fallback is a dir relative to an env var: `{code_root_dir}` (Windows and Linux),
    `{my_notes_path}` (both) or `{ps_profile_path}` (Windows only). The libs' `ProjectDir` /
    `custom_completion_root` take a path relative to `code_root_dir`. For the others, build the
    path from the env var in a value helper.
  - Linux scripts under `$HOME/.local/bin/my_scripts/...` have no env var: `$HOME` paths are
    fine there.
- **Nothing sensitive.** These files are pushed to git. Never write tokens, passwords, API keys,
  local / tailnet IPs or other private info (MAC addresses, emails, SSIDs, ...) in a `.zsh` or
  `.ps1` completion file, its comments and examples included. Loopback (`127.0.0.1`, `localhost`,
  `0.0.0.0`) is fine. A helper that reads a conf, env file or env var at Tab time offers only
  names (keys, PC names), never the secret values. Check each new or changed file for this before
  committing.
- **Common names.** An exe or script name that is not unique (`client`, `explorer`, `build`,
  `run`, `main`) completes only inside its project: `RequireRoot` (PowerShell), or
  `custom_completion_root -m ... || { _default "$@"; return }` (zsh). Launchers always do this:
  outside their project, and for verbs they don't handle, the shell's normal completion runs.
- **OS-specific args.**
  - Each shell's file follows its own OS: the `.ps1` mirrors the Windows script / build, the
    `.zsh` mirrors the Linux one.
  - When a script exists as both `foo.ps1` and `foo.sh`, read both and write both files. Where
    their args differ, each file gets its own script's args. Note the differences in a header
    comment of each file.
  - A Windows-only ps1 (no .sh) gets only the `.ps1` file. A Linux-only sh gets only the
    `.zsh` file.
  - Values that depend on the OS (gfx backends, paths, exe suffixes) come from the OS checks in
    `_gfx` or from `$IsLinux` / `$OSTYPE`.
- **Names to register.**
  - Register the exe or script name without the extension in PowerShell. `.exe`, `.ps1` and
    `./`, `.\` paths all map to it.
  - In zsh, register both the bare name and the name with its suffix (`foo foo.exe`, `foo.sh`,
    `foo.py`).
  - PowerShell aliases resolve to their target: `.ioq3` -> `my_scripts\ioq3.ps1`, so register
    `ioq3`. An alias of a function needs the function name registered.
  - zsh expands aliases before it completes, so register what the alias expands to. Lines
    through `_source_or_run <script>` (the `.foo` aliases of .zshrc) complete as the script's
    own line (`CUSTOM_COMPLETION_WRAPPERS`). Add any new wrapper function of that kind to that
    list.
  - A new alias in either profile: make sure its target has a completion file, or add one.
- **ps1 `param()` scripts.** PowerShell already completes their parameter names. A completion
  file takes over the line: list the parameters as literal options (`Name = '-Targets'`), their
  values and the positionals.
- **Short option style.** Mirror the parser:
  - getopt short options take `Short`;
  - long options take `Long` (`--x` / `--x=`);
  - single-dash words (`-shaders`, go's `-tags`) take `Name`;
  - `-p:Name=value` styles take `Prefix`;
  - options that can be given more than once take `Repeat`.
  - In zsh, use `-x+` / `--x=` only when the parser takes the value in the same word too.
    A parser that only reads the next word gets `-x` / `--x`.
- **Settings stay as they are.** Leave the auto setting (`$CustomCompletionAuto` /
  `CUSTOM_COMPLETION_AUTO`), the key (Alt+s) and the Tab menu toggle (`$CustomCompletionTabMenu`)
  alone. A new file needs no profile or .zshrc edit: the loader picks it up.
- **The libs** are changed only when a file needs something they lack. Keep both shells' libs
  equivalent, document the new field in the lib header, and re-run the existing files' checks
  afterwards.

## Checking

**PowerShell**: load the profile in a fresh `powershell -NoLogo -File <test.ps1>` from the
scratchpad, cd into the project, and call the engine on the line text:

```powershell
. $PROFILE 6>$null *>$null
Set-Location "$env:code_root_dir\dev\x\gfx\wc_clean_new_rs"
foreach ($line in 'cargo run --features ', 'cargo run -- -x ', '.\target\release\wc_clean_new_rs.exe -m 53') {
    $m = Get-CustomCompletionMatches $line          # $null: the shell's own completion runs
    "{0,-40} {1}" -f "'$line'", $(if ($m) { ($m.Results | Select-Object -First 8 | ForEach-Object CompletionText) -join ' ' } else { 'previous Tab' })
}
```

Check every option and helper of the new file. Also check one line outside the project (it
must fall back), an alias, and one line of each existing file (nothing broke). A helper that
reads files should take well under ~100 ms once cached.

**zsh**: where zsh is installed, run `zsh -n` on each file and try it in an interactive shell:
`source ~/.config/zsh/completions/_lib.zsh`, then Tab through the same lines. An agent drives
that shell through its own tmux server: `tmux -S <scratch sock> new-session -d 'zsh -i'`,
`send-keys -l` the line, `send-keys Tab`, `capture-pane -p` (`-e` tells autosuggestions' ghost
text, colour 90, from the buffer).

`zsh -n` passes these, and each one breaks the completion at Tab time. Check every file for
them:

- A `\`-continued `_arguments` call holds no blank line, comment line or space after a `\`:
  the call ends there, and the specs below it run as commands.
- An assignment's subscript holds no bare `|` (a pipe: `cache[$key|films]=`) or `$var:x` (a
  modifier: `$key:tests` is `$key:t` + `ests`). Build the key in a variable first:
  `cache[$films_key]=`.
- Every `_arguments` option spec starts with `-` or `+`. A bare-word keyword (build.sh's
  `silent`) goes in a rest-args spec: `'*:keyword:((silent\:"reduce logging"))'`.

With no zsh (the Windows PCs), check that quotes and brackets balance and the three points
above, and say in the report that the zsh side is untested.
