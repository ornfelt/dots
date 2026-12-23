---
name: neovim-fork
description: "Use when fixing a bug in neovim or vim, when preparing, reviewing or following up a PR to neovim/neovim or vim/vim, when changing, merging or building the user's neovim fork (ornfelt/neovim), and when a neovim build fails on zig or libghostty. Covers what the fork changes, whether a fix belongs to Neovim or Vim, both projects' PR and AI disclosure rules, how a PR and its outcome get into the fork's master, and the zig setup."
---

# My neovim fork and upstream PRs

"I" is the user. Facts checked 2026-12-23. Both projects change their rules: read the current
`CONTRIBUTING.md` and `AGENTS.md` on `upstream/master` before a PR, and tell me when something here
is outdated.

| | Neovim | Vim |
| --- | --- | --- |
| My clone | `{code_root_dir}/dev/c/neovim` | `{code_root_dir}/code/c/vim` |
| `origin` (my fork) | `ornfelt/neovim` | `ornfelt/vim` |
| `upstream` | `neovim/neovim` | `vim/vim` |

## What my fork changes

My fork's master is upstream's master plus some small custom changes. `git diff
upstream/master...origin/master` shows the current state:

- The fast start: opening nvim can be quite slow on Windows, and this makes it faster. Linux doesn't
  need it. `NVIM_FAST_START` switches it; the background is in
  `{my_notes_path}/nvim_fast_start_windows.txt`.
- The build / run scripts: `run-custom-nvim.ps1` (Windows) and `run-custom-nvim.sh` (Linux).
- A few small fixes for upstream bugs, `(upstream bug from <sha>)` in their commit subject.

A clone's `master` can track `upstream/master`, so name the remote: `git pull --ff-only origin master`,
`git push origin master`. Upstream is merged in by the `fork-upstream-merge` and
`upstream-mastermind` skills (in `{code_root_dir}/dev/x/gfx/.claude/skills`).

## Neovim or Vim?

When I notice an upstream bug worth fixing, I usually add the fix in a new branch, based on
`upstream/master`, and do an upstream PR. First decide where it belongs:

- **Vim**, when it is a Vim issue: it also happens in `vim --clean`, in code Neovim inherited. Also
  Vimscript runtime files and filetype detection, which Neovim wants in Vim first. Do the PR from my
  Vim fork. Neovim then gets the fix as a `vim-patch:` commit.
- **Neovim**, when it is Neovim-specific: Lua, LSP, treesitter, the API, the UI, `:terminal`, or code
  that Vim doesn't have.
- **Both**, when both have the bug but their code differs too much for a `vim-patch` (the `//e` crash:
  neovim #42345 and vim #21533).

## PR rules

Always follow upstream's rules on formatting, linting, titles and AI disclosure. The commits, the code
and the PR description should look like the project's own: read a few recent merged ones of the same
kind first. Neither project wants `Co-Authored-By` for an AI.

| | Neovim | Vim |
| --- | --- | --- |
| Title / subject | `fix(scope): <the problem>`: conventional commits, under 72 characters, for a bugfix essentially the first sentence of Problem | The problem in one sentence, no prefix (runtime files: `runtime(<lang>): ...`) |
| Body | `Problem:` and `Solution:`, short; no "Testing" section | `Problem:  ...` and `Solution: ... (Jonas Ornfelt).`, then the PR template's checkboxes |
| AI disclosure | The trailer `AI-assisted`, without the model or the service | The trailer `Assisted-by: <AI tool>` |
| Sign-off | - | `git commit -s` |
| Before pushing | `make format`, `make lint`, `make lintcommit` | No new warnings; the style of the file being edited (`runtime/doc/develop.txt`) |
| Test | Required | Required where possible: fails before the fix, passes after |

- **Neovim** closes AI "one-shot" PRs and verbose descriptions, and may block the author. Open the PR as
  a Draft; it becomes ready for review only after I have reviewed the code myself.
- **Vim** doesn't accept generated commit messages, PR descriptions or answers to reviewers: I write
  those. Give me the facts to write from, and check spelling and grammar.
- One issue per PR, and no unrelated changes in the diff.

Always suggest that I do a self-review of the PR before it is ready for review: `/self-review` where it
is installed (only I can start it), otherwise `/code-review`.

## After the PR is opened

1. Merge the fix into my fork's master directly, without waiting for upstream. Use `git merge <branch>`
   rather than a cherry-pick: rim's sync compares hashes and would list a copy as a second commit.
   Merge upstream into master first when the branch is based on a newer upstream commit, so that this
   merge adds only the fix.
2. If the maintainers modify the PR instead of merging it as is, or discard it, follow their reasoning
   (trust them) and do the same on my master: take their version, or revert the fix. The exception is
   when I explicitly say that I want it as a custom fix in my fork.
3. Vim shows a merged PR as **closed**, because the maintainer commits it as `patch 9.x.y`. Look for it
   in `git log upstream/master` before treating it as discarded.

My Rust port of Neovim, rim (`{code_root_dir}/dev/rs/rim`), follows my fork's master commits. That is
handled separately, by the sync mode of its own `c-rust-neovim` skill.

## libvterm and libghostty

I once reported a security issue in Neovim's vendored libvterm (GHSA-jxx8-mgjm-g43x). It was closed with:
"libvterm will be replaced with libghostty, not interested in more reports on libvterm". The report is
not public: never put its title or contents in a public repo, issue or PR.

The replacement is done: Neovim's master uses libghostty-vt since 2026-12-12 (#43184). 0.13 and older
still have libvterm. So:

- Don't report libvterm issues to Neovim, for 0.13 and older either.
- `:terminal` bugs on master are worth reporting again. One in libghostty itself belongs to
  `ghostty-org/ghostty`.
- If the maintainers change their minds, suggest that I update this section.

## Zig

Building Neovim's master (and rim) needs zig 0.17.x since the switch to libghostty; `BUILD.md` and
`minimum_zig_version` in `build.zig.zon` have the current version. It is used when the dependencies are
built, so a normal rebuild works without it.

- **Linux:** Debian has no package for it. The tarball from https://ziglang.org/download/ (checksum
  verified) is unpacked in `~/.local/zig/<version>`, and `~/.local/bin/zig` is a link to it.
- **Windows:** `winget install zig.zig` or `scoop install zig`.

When Neovim moves to a newer zig:

1. Linux: unpack the new version next to the old one, then
   `ln -sfn ../zig/<version>/zig ~/.local/bin/zig`. Windows: `winget upgrade zig.zig` or
   `scoop update zig`, and check that `zig version` is the series Neovim wants.
2. Update the zig version in `run-custom-nvim.sh` (`ZIG_VERSION`) and `run-custom-nvim.ps1`
   (`$ZigVersion`).
3. Build with the script, then delete the old version.
