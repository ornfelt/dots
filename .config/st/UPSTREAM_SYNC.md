# st upstream sync ledger

Maintained by the `st-upstream-sync` skill. A hint, not the source of truth - the code is.

Upstream: <https://git.suckless.org/st>, `upstream/master`.
Fork point: `6009e6e` - Clear screen: Fix edge case (2024-12-06)
High-water mark: `fdaadd5` `config.def.h: add a comment to prevent a user config error` (every row up to and including this one is decided)
Upstream HEAD when last checked: `fdaadd5` `config.def.h: add a comment to prevent a user config error` (2026-12-05)
Remaining: `0` (`pending` and `asked` rows)

Statuses: `pending` (not looked at yet), `applied` (landed as upstream wrote it, conflicts resolved
the usual way), `adapted` (landed, but reshaped for the fork), `partial` (part landed, part
skipped - the notes say which), `skipped` (a merge that changes nothing, already in the code under
another message, or deliberately not landed), `asked` (waiting on an answer from the user, nothing
written).

Origin: `upstream` (on upstream's own first-parent line), `fork` (reached `upstream/master` only
through a merge - a contributor's fork or branch), `merge` (a merge commit).

Handling: `as-is` (landed as upstream wrote it - textual conflict resolution that keeps the fork's
customizations and the config.h mirror included), `needed` (changed because the fork needed it),
`requested` (changed, or skipped, because the user asked). Anything but `as-is` has an entry under
Special handling.

| # | Date | Commit | Origin | Subject | Status | Handling | Fork commit | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2025-01-30 | `98610fc` | upstream | Do not interpret CSI ? u as DECRC | applied | as-is | `1b452b5` | Found by subject (setup). Landed indented with spaces instead of tabs; the indentation was restored to upstream's by fork commit `8ccd8e4`. |
| 2 | 2025-07-27 | `f114bce` | upstream | Eat up "CSI 58" sequences | applied | as-is | `e21b4c7` | Found by subject (setup). Same diff as upstream. |
| 3 | 2025-08-09 | `d6c4318` | upstream | Support OSC 110, 111, and 112 for resetting colors | applied | as-is | `9f216df` | Found by subject (setup). Same lines as upstream, but the merge put the inner OSC switch's closing brace before the new cases, so they were unreachable; fixed by fork commit `955be85` (fix OSC 110/111/112 being unreachable). |
| 4 | 2025-08-09 | `5a4666c` | upstream | add a few comments | applied | as-is | `5b908c0` | Found by subject (setup). Same diff as upstream. |
| 5 | 2025-08-09 | `6e97047` | upstream | bump version to 0.9.3 | applied | as-is | `310bbe9` | Found by subject (setup). config.mk version bump. |
| 6 | 2025-12-02 | `0723b7e` | upstream | Disable bracked paste in reset | applied | as-is | `d8b1e48` | Found by subject (setup). Same diff as upstream. |
| 7 | 2026-01-16 | `688f70a` | upstream | st: guard tsetdirt() against zero-sized terminal | applied | as-is | `a59f4c8` | Found by subject (setup). Same diff as upstream. |
| 8 | 2026-07-02 | `04ce0d6` | upstream | fix async-unsafe error paths in sigchld() | adapted | needed | `a07d65f` | Found by subject (setup). sigchld() carries the externalpipe reaping block; upstream's change was applied around it and its `die()` also became `_exit(1)`. The handler was later reworked by fork commit `03f1696`. |
| 9 | 2026-10-16 | `3caed3e` | upstream | check XGetWMHints() return value | applied | as-is | `07b0e06` | Applied cleanly (x.c, xseturgency()). |
| 10 | 2026-10-16 | `2f02c15` | upstream | add some range checks for ATTR_WIDE and ATTR_WDUMMY | applied | as-is | `f405312` | Applied cleanly (st.c, tsetchar() and draw()). The fork's other ATTR_WDUMMY users (ligature code in x.c/hb.c) don't index `x-1`, so nothing else needed the guard. |
| 11 | 2026-10-16 | `fdaadd5` | upstream | config.def.h: add a comment to prevent a user config error | applied | requested | `d68ad8b`, `69d3540` | Applied cleanly; the same comment is mirrored into config.h. Replayed: the fork's xresources patch also loads `tabspaces` from Xresources without checking it, so `st.tabspaces: 0` hung st; follow-up `69d3540` makes config_init() fall back to the compiled-in value. |

## Special handling

- Row 8, `04ce0d6` (`needed`): the fork's sigchld() also reaps externalpipe children in a
  `pid != p` block that called `die("wait: ...")`. Upstream's diff did not cover that block. It was
  kept, with upstream's intent carried into it: `die()` became `_exit(1)` and `errno` is restored
  before its `return`. Found during setup from fork commit `a07d65f`.
- Row 11, `fdaadd5` (`requested`): upstream's commit was landed unchanged as `d68ad8b`. On replay,
  follow-up fork commit `69d3540` (xresources: ignore tabspaces 0) was added. The fork's
  Xresources patch reads `tabspaces` from `st.tabspaces` without checking it, so a value of 0 made
  the tab-stop loops in st.c never end. config_init() in x.c now saves the compiled-in value before
  loading resources and, if the result is 0, warns on stderr and restores it. This touches only the
  fork's code. The user asked for it: asked "what do you recommend doing as a fix for the bug?",
  then answered "yes" to landing the recommended fix.

## Flagged for upstream

None.

## Open questions

None.
