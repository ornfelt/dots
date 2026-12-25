---
name: save-findings
description: "Save the findings of a conversation or investigation as a Markdown file in {my_notes_path}/mds/findings that a later session can pick up - questions, answer, what was done and found, decisions, current state, open points - committed and pushed in my_notes. Use when asked to save, write up or document findings, a conversation or a session to a findings file or my notes, or to update a findings file; not for a summary in chat or a prompt for the next session."
---

# Save findings

Writes up the conversation (or an investigation) in `{my_notes_path}/mds/findings`, one Markdown file per topic, so
the user or a later session reads it instead of repeating the work. The file is committed and pushed in my_notes.

## Files

- `<skill dir>/scripts/findings.py` (`python3`, `python` on Windows; options go before or after the subcommand):
  - `dir`: the findings folder (`--dir` or env `FINDINGS_DIR` override it).
  - `find [keywords]`: ranks the findings files by keyword in file name, title and text; none lists all, newest
    first.
  - `new <name> --title "<title>"`: creates `<name>.md` (lower-case snake_case) from the template, dated today;
    refuses an existing file.
  - `check <file>`: errors (exit 1) for secrets, tokens, the values of secret-looking env vars, personal and
    organisation numbers (SE, NO, FI, checksum-validated) and IBANs; warnings for e-mail addresses, card-like and
    bare 10-digit numbers and home directory paths. It skips a line holding `findings-ok`: mark only a checked
    false positive, as `<!-- findings-ok -->` in prose or a comment in code.
- `<skill dir>/findings_template.md`: the layout of a findings file.

## Steps

1. **Pull** my_notes: `git -C "${my_notes_path:?not set}" pull --rebase --autostash` (PowerShell: stop when
   `$env:my_notes_path` is empty). A conflict - a failed rebase, or `Applying autostash resulted in conflicts` even
   with exit code 0 (then the files hold conflict markers, `git status` shows `UU`, and the changes are also in
   `git stash list`): run `git -C "$my_notes_path" rebase --abort` only while a rebase is in progress, report it and
   stop; never resolve it.
2. **Gather** from the conversation; when it was compacted, from the session transcript if the agent keeps one
   (e.g. `ls ~/.claude/projects/*/"$CLAUDE_CODE_SESSION_ID".jsonl`, subagent runs in `<that id>/subagents/`), else
   from the summary:
   - the questions and requests in the user's own words ("(paraphrased)" when the words are lost), and why they
     were asked;
   - what was read: repos, files, branch or commit, URLs;
   - every command, script, query or test that taught something, exactly as it ran (the fixed version if it was
     corrected), from the transcript or saved files, never from memory; one that cannot be recovered exactly is
     described in words; leave out ones that only fixed a typo or failed;
   - where each is saved; a script kept only in a scratch or temp dir is inlined when short, else noted as not
     kept;
   - what changed: files written, commits (repo, branch, hash, subject), pushes, installs, config outside repos;
   - results, with their date when it is not today, and the PC (hostname) or OS when it matters;
   - decisions with their reason and the options rejected, approaches replaced along the way, corrections,
     unconfirmed points, open questions;
   - this session's id (e.g. env `CLAUDE_CODE_SESSION_ID`), the folder it was started in and the PC, for the resume
     command in History; no id: leave the command out.

   Several unrelated topics get one file each (steps 3-7 per file, one commit each); ask which to save when that
   is unclear.
3. **Find an existing file**: `findings.py find <3-5 topic keywords>`, then read the best matches. Same topic:
   update it (step 5). Otherwise `findings.py new <topic_name> --title "<title>"`, named after the subject
   (device, system, repo), not one symptom, without a date (e.g. `keychron_k8_pro_qmk_firmware`).
4. **Write a new file** in the template's layout, in English:
   - Question: quote the user's words, with an English translation below when they were in another language.
   - Short answer first: one bullet per question or request, and/or one small table.
   - Background: only what the rest needs.
   - What was done and found: one subsection per step, its commands in fenced blocks tagged with their language,
     then its result. An approach replaced along the way stays, marked superseded with why, and "local only" when
     its commit was reset or never pushed.
   - Decisions; Current state and how to pick up (where everything is, what is verified or untested, the next
     step); Caveats and observations (limits, unconfirmed observations); Possible follow-ups (later or conditional
     work, open questions); History.

   Content already committed elsewhere (a README, notes) is referenced by repo path and commit; copy only the
   commands needed to pick up. Done when every item from step 2 is in the file or referenced.
5. **Update an existing file** instead of adding a duplicate:
   - new questions and requests under Question, with their date;
   - Short answer and Current state refreshed so they are true now;
   - new steps as new subsections; replaced results marked superseded, never deleted;
   - what turned out wrong under Caveats ("Corrected yyyy-mm-dd: ...");
   - a History line with this session's resume command, as in the template.
6. **Verify**:
   - hashes, branches, push state and paths against their repos, with read-only `git log`, `git status -sb`,
     `ls`; a hash is cited as pushed only when `git branch -r --contains <hash>` lists a branch;
   - every derived number (sums, ratios, percentages) recomputed with a calculation, not by head, and compared
     with the command output;
   - `findings.py check <file>`: fix every error and every home-path warning (mask as `19XXXXXX-XXXX`, remove the
     value, or write the path as in Rules), judge the other warnings, rerun until it reports no errors.
7. **Commit and push** only the findings file, without asking and without a co-author trailer; `<topic>` is the
   file name without `.md`:

   ```bash
   git -C "$my_notes_path" add -- mds/findings/<topic>.md
   git -C "$my_notes_path" commit -m "mds/findings: add <topic>" -- mds/findings/<topic>.md   # or: update
   git -C "$my_notes_path" push
   ```

   A rejected push: pull as in step 1, push again. Any other push failure: keep the commit and report it. Other
   changes in my_notes stay uncommitted; commits already ahead of the remote (`git log @{u}..` before the commit)
   go out with the push.
8. **Report**, per file: its path, new or updated, the short answer in a line or two, the commit (hash, subject) and
   push, other commits the push took along, and what was left uncommitted in my_notes.

## Rules

- English and Markdown.
- Every fact traces to something done in the conversation; mark unconfirmed observations, and never claim a
  command, test or check that was not run.
- The file goes to a GitHub repo: no secrets, tokens, env var values, credentials or other people's personal data.
  The user's own GitHub user, handles and repo URLs, and session ids, are fine.
- Paths: `{my_notes_path}`, `{code_root_dir}` (only for its `dev/` and `code/`), `{ps_profile_path}`, else `~`;
  in commands the same vars as `"$<var>"` (bash) or `$env:<var>` (PowerShell), and `~`. Never the home directory
  spelled out.
- A command stays as it ran, except: the path rewrites above, and a scratch or temp dir written as `<scratch>`. A
  file moved or renamed since gets a "now at `<path>`" note.
- One file per topic: update, never duplicate.
