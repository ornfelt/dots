<!-- code-dirs-map: keep - this file quotes the old code dir names on purpose -->

# Paths written as `{name}/...`

When a path is given with a leading `{...}` segment, assume the part in braces is an
**environment variable** on this system, and resolve it from the environment.

Examples:

- `{my_notes_path}/ideas/generic_skill_file.txt`
- `{conf_dir}/nvim/init.lua`
- `{ps_profile_path}/Microsoft.PowerShell_profile.ps1`
- `{code_root_dir}/dev/x/gfx/print_collision_exports.py`

`my_notes_path`, `conf_dir`, `ps_profile_path` and `code_root_dir` are environment variables.
The same holds for any other name used this way.

# Generic skills

These apply to general work - writing scripts, tools, and new projects. They live in
`~/.claude/skills` and are picked up automatically when the situation matches; no need to be asked
for by name.

| Skill | Use it when | What it asks for |
| --- | --- | --- |
| `no-magic-values` | Writing or extending code. | A literal used in more than one place for the same purpose becomes a named constant. Don't over-extract one-offs. |
| `minimal-code-changes` | Updating existing code or pasted content. | Change only what the goal needs - leave unrelated code, formatting and comments alone. |
| `script-colored-prints` | Writing a ps1, bash or python script that prints information or summaries. | Colored print helpers near the top of the script; in python also enable Windows ANSI once at startup. |
| `script-cli-conventions` | Writing a script or CLI tool that takes arguments. | Commented usage-examples block, a debug option that prints an equivalent shell command (ps1 on Windows, bash on Linux) reproducing the run instead of executing it, case-insensitive default plus recursive/other switches, dir/file accepted as positional *and* named arg. |
| `confirmation-prompt` | The user asked for a yes/no confirmation in a script or code change. | `y`/`yes` case insensitive means go ahead; anything else, including empty, means no. |
| `project-logging` | Creating a project of several files where logging is useful. | A `Log` module modelled on the reference implementations bundled with the skill (C, C#, Java, Go, Python, Rust); other languages replicate `Log.cs`. |
| `preprocessor-directives` | Adding a preprocessor directive, definition or conditional-compilation flag. | Directives in C/C++/C#, cargo features in Rust, build tags in Go, a static const class in Java/Python and similar. |
| `shell-completions` | A new project exe / launcher (`dotnet run`, `cargo run`, `go run`, `python`, a build script), script or profile / .zshrc alias, or new / changed args in one. | A tab completion file for both shells, `{ps_profile_path}/completions/<name>.ps1` and dotfiles `.config/zsh/completions/<name>.zsh`, on the shared libs there: every arg with value helpers, OS-specific args per OS (`.ps1` + `.sh` pairs read both), paths by markers and `code_root_dir` / `my_notes_path` / `ps_profile_path`, never exact. |

`project-logging`'s references are copies of real Log sources in gfx / my_wow:
`{code_root_dir}/dev/x/gfx/sync_log_templates.py` refreshes them in `~/.claude/skills`.

Do **not** apply these generic skills when translating a project from one language to another,
unless the user asks for it - the porting rules take precedence there. The exceptions are
`preprocessor-directives`, which applies to ports as well, and `shell-completions`, as a port's
final step when it adds a runnable exe or changes CLI args (it writes only to the completion dirs).

This file and these skills are deployed from the dotfiles repos (`.claude/` in `{ps_profile_path}`
and dotfiles: `update.ps1` / `setup.sh`) and synced back by `up.ps1` / `up.sh` / `update_dots.sh`:
change them in one place and keep the other copies the same.

# Constants, not repeated literals

In code I write or change - any language, tests too - a string or number used in more than one place gets a named
constant or variable, and so does a value whose meaning isn't obvious from the literal (file names, env var and config
keys, exit codes, limits, timeouts, sizes). Define it once and use the name everywhere, e.g.
`CONFIG_FILE = "settings.json"`, `MAX_RETRIES = 3`, `DEFAULT_PORT = 8080`. The `no-magic-values` skill has the details,
and like it this doesn't apply to ports (see above).

- Reuse an existing constant first. Otherwise put the new one next to the code that owns the value (e.g. a CLI's exit
  codes in its entry module, not in a shared utils file).
- Tests use the program's own constant when they mean that value. Test data a test file repeats (sample paths, ids,
  names) becomes constants at its top.
- Keep a literal where the literal itself is the point (e.g. a test that `"Settings.JSON"` is rejected for its case),
  and for obvious one-offs such as `0`, `1` or `""`.
- A constant only names a value; it never becomes a hidden default, e.g. a fallback file path a caller silently gets
  when it forgets to pass one.
- Only change the lines the task touches. Mention other repeated literals instead of refactoring them unasked.

# Comments on settings don't say how they are set

A comment on a setting (a switch, option or constant) says what it does and what its values mean, never what it is set
to or what the default is ("off by default", "(default)", "off for now"): the value is right there in the code, and the
comment is wrong as soon as I change it. The same goes for comments elsewhere, e.g. in a file header: name the setting
(`M.show_spend`) instead of its current state.

# Reusable scripts instead of one-off commands

In general, try not to do things without creating a reusable script or tool for it that I can use myself later.

- For example, when I mention that all gfx Android apps should be rebuilt onto my Android phone and briefly tested to
  see that they still work, do it through scripts, keep track of what the scripts produce to see that it is correct,
  and adapt / fix them when it isn't. Or when I ask for something specific to be tested in neovim or a custom wow
  client or server, write a script for testing it (when that makes sense), so I can reproduce it later.
- If such scripts already exist, reuse them, adapted / extended for the specific thing being tested. Extend or improve
  an existing script when that makes things easier, or create a new one when that is more appropriate. A skill's or
  project's own scripts and test harness come first.
- No scripts for very specific, one-off things that most likely won't need to be done or tested again.
- The generic script skills apply to them (`script-cli-conventions`, `script-colored-prints`, `shell-completions`),
  and they are committed by the task's usual commit rules.

Write a brief, standardized note of what the scripts do, what was tested, with which arguments (if any), when, and the
results - like the ai_logs of my copilot `query-splunk` / `query-db` skills. It goes in an `ai_log.txt` next to the
scripts (same repo, new entries appended at the end), or in the ledger of a project or skill that already keeps one
(`STATUS.md`, ...). The file starts with one line per script on what it does, then one entry per run that taught
something:

```
build_android_apps.py - builds + installs every gfx android app; --smoke starts each and checks logcat

------------------------------------------------------------------
2026-12-27 14:47 | lenovo2, Windows | gfx android apps after a gfx sync
------------------------------------------------------------------
python build_android_apps.py --apps all --smoke
# 7 built and installed; 6 started and rendered, voxel: vk init crash
# => voxel needs GFX_ENABLE_TARGET_FRAMEBUFFER on Adreno; fixed, rerun OK
```

- Header: local date and time in the short form `yyyy-MM-dd HH:mm`, the PC and OS, what was tested and why.
- The command exactly as run, arguments included, so it can be rerun.
- The results as `#` comments (what passed / failed, counts, where the full output is), not the full output, and a
  `=>` line with the conclusion that matters later.
- No secrets or personal data in it: the log is committed.

# Code dirs renamed (2026-12-12/13)

The code dirs under `{code_root_dir}` were renamed on every PC:

- `Code2` -> `dev`, `Code` -> `code`
- subdirs short and lowercase: C# -> cs, C++ -> cpp, Rust -> rs, Python -> py, Javascript -> js, General -> x,
  kotlin -> kt, ruby -> rb, f# -> fs, Latex -> tex, the rest only lowercased
- `Code2/Wow/<section>/<repo>` (tools, acore, tcore, classic, hacking, ...) flattened into `dev/wow/<repo>`; a repo
  name from two owners is `<owner>-<name>` (e.g. azerothcore-wiki / vmangos-wiki)

When an old path (`Code2/...`, `Code/c++/...`, `Code2/Wow/tools/...`, a `C#` / `C++` / `General` subdir) turns up in a
file that is used (script, config, note, skill), it is a leftover: fix it to the new path, don't treat it as a second
valid layout. `python {my_notes_path}/scripts/env/update_code_paths.py <file>` does the mapping (`-n -d` shows the
rewrite first; the name table is in `code_dirs_map.py` next to it). Leave alone what records the past (logs, crash
dumps, shell history, captures, build output), files with a `code-dirs-map: keep` marker (they describe the rename on
purpose), and upstream repos (only my own local edits there, never commit). Commit such a fix only in my own repos,
pulling first. A CMake build dir whose cache the move cleared needs a configure before its next build
(`reconfigure_builds.py -n --show-cmd` prints the command).

# nvim and wezterm config docs

My nvim and wezterm configs are documented in `{my_notes_path}/scripts`: one md note per lua file at the same relative
path, stamped at its top (`Commit:` / `Date:`) with the last windows_dots commit of that lua file. windows_dots is
`{ps_profile_path}` on Windows, `{code_root_dir}/dev/x/windows_dots` on Linux.

| Config, in windows_dots | Notes | Check script |
| --- | --- | --- |
| `nvim/` | `vim/nvim_mds/` | `vim/md_commit_check.py` |
| `wezterm/` | `wes/wezterm_mds/` | `wes/wezterm_md_check.py` |

When one of these configs changes, from any session and however small the change, its notes follow in the same task:

1. With the change: read the note of each changed lua file and correct what no longer holds. A new file gets a note, a
   deleted file's note goes, a renamed file's note moves along. `README.md` too when files, settings, tests or the load
   order change.
2. When a lua file changed, write `KEYMAPS.md` again (it holds line numbers): nvim's with `vim/nvim_keymaps_md.lua` (the
   command is in its header), wezterm's with the command in its notes' `README.md`.
3. Once the commit is pushed to windows_dots (a rebase before that changes its sha):
   `python <check script> --file <lua path> --force-update` stamps the note, `--file` repeatable, the path relative to
   the config's dir. Do it also when the text needed no change, but only after reading the lua file's commits since the
   old stamp: a stamp says that the note was checked against that commit.
4. Done when `python <check script> --no-create-missing --only-outdated` lists nothing (without `--no-create-missing` it
   creates empty notes). Then commit the notes in my_notes by name, `nvim_mds: <what>` / `wezterm_mds: <what>`, and push.

A config change that isn't committed yet: do steps 1 and 2, and tell me that the stamps wait for `dots-sync`, which
checks them on every run. The format of a note is in the `nvim-config-revamp` / `wezterm-config-revamp` skills (gfx).

# Android app stamps

Every Android app in `{code_root_dir}/dev/java/my_java/2026` stamps the git revision it was built from into its apk:
`2026/app_stamp/app_stamp.gradle.kts` runs git at every build and writes the commit and the tree of each source dir into
the manifest's `com.jonas.app_stamp`. PcRemote's Apps screen, which each app's "Up to date? (PcRemote)" button opens,
has a PC compare it with my_java's origin (fetch only). A build of an app that applies the script needs nothing extra; a
new app there gets the three lines in `2026/README.md` ("App stamps"): the `apply(from = ...)` after its `plugins {}`,
the meta-data in its manifest and the button. From a terminal, `python {my_notes_path}/scripts/bg/apps_remote.py --adb`
checks the phone and `python 2026/build_install_apps.py --stale` rebuilds and installs what is behind.

# My neovim fork and upstream PRs

My neovim fork (`{code_root_dir}/dev/c/neovim`, `ornfelt/neovim`) is upstream's master plus some small custom
changes: a faster start for Windows, the `run-custom-nvim` build scripts and a few bug fixes. Use the
`neovim-fork` skill before you fix a neovim or vim bug, work on an upstream PR, or build the fork. These points
also hold when you merge upstream into the fork or sync a port of it:

- A fix goes into a new branch and an upstream PR, and is merged into my fork's master directly.
- If the maintainers change or discard the PR, trust their reasoning and do the same on my master, unless I
  explicitly say that I want it as a custom fix in my fork. A closed vim PR is often merged, as a patch.
- A Vim issue goes to Vim instead, through my vim fork (`ornfelt/vim`).
- Follow upstream's rules on formatting, linting, titles and AI disclosure (they differ between the two), and
  always suggest that I do a self-review of the PR.
- Don't report libvterm issues to neovim: its master has libghostty instead, which needs zig 0.17 to build.
- rim (`{code_root_dir}/dev/rs/rim`), my Rust port of neovim, follows my fork's master through its own sync skill.

# Secrets in user env vars (Windows) and ~/.bash_profile (Linux)

Each PC keeps its secret env vars - GitHub tokens (`GITHUB_TOKEN`, `ALT_GITHUB_TOKEN`), pc_remote's token and the ntfy
topics (`pc_remote_token`, `pc_remote_ntfy_*`, `claude_ntfy_topic`), API keys, passwords and the like - where no repo
holds them:

- Windows: Windows **user env vars** (HKCU\Environment), which every process sees, not only PowerShell.
  `{ps_profile_path}/env.ps1` (gitignored, dot-sourced by the PowerShell profile) keeps no secret values once
  `{my_notes_path}/env/move_env_to_user.ps1` has moved them there; until then it may still hold some.
- Linux: `$HOME/.bash_profile` (`export KEY="value"` lines, sourced by `.zshrc`, so every zsh has them), and for the
  pc_remote_* ones `~/.config/pc_remote/pc_remote.env` too (pc_remote's systemd unit reads it). The dotfiles repo keeps
  only a blank template of .bash_profile, which `update_dots.sh` rewrites with the keys empty.

How they are checked and kept the same across the PCs and the phone's apps, git auth included:
`{my_notes_path}/env/env_vars_setup.txt`.

**Never read, print or show these files' contents or the values of these env vars** - no `cat` / `Get-Content` /
Read of env.ps1, .bash_profile or pc_remote.env, no content-mode grep over them or over the dir that holds them
(`$HOME` on Linux; use names-only output, e.g. `files_with_matches` / `grep -l`, or exclude `env.ps1` /
`.bash_profile`), no `echo $env:GITHUB_TOKEN` / `echo $GITHUB_TOKEN`, no
`[Environment]::GetEnvironmentVariable(...)` / `GetEnvironmentVariables('User')` / `reg query` output with values,
`Get-ChildItem Env:` with values, `gci env:`, `set`, `env`, `printenv` or `export -p` dumps, and no phone app's
`shared_prefs` printed unmasked. Checking that a var is set is fine by name and length only (or by the fingerprints the env-var check in
env_vars_setup.txt compares); a script that needs a value reads it from the environment itself (e.g. a git credential helper reading `$GITHUB_TOKEN`), and any output that
could contain one is redacted before it is shown.
