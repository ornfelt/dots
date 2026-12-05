# dwm upstream sync ledger

Maintained by the `dwm-upstream-sync` skill. A hint, not the source of truth - the code is.

Upstream: <https://git.suckless.org/dwm>, `upstream/master`.
Fork point: `cfb8627` - Avoid unsigned integer underflow in drw_text() (2024-10-30)
High-water mark: `1563572` `replace strncpy with snprintf()` (every row up to and including this one is decided)
Upstream HEAD when last checked: `1563572` `replace strncpy with snprintf()` (2026-12-05)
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
| 1 | 2025-08-09 | `693d94d` | upstream | bump version to 6.6 | applied | as-is | `70f53e4` | Found by subject (earlier sync). config.mk only. |
| 2 | 2025-08-12 | `74edc27` | upstream | config: make refreshrate for mouse move/resize a config option | applied | as-is | `62a8995` | Found by subject (earlier sync). `refreshrate = 120` mirrored into config.h; dwm.c hunks differ only in indentation. |
| 3 | 2025-09-27 | `93f2686` | upstream | cleanup schemes and colors | applied | as-is | `cbe174e` | Found by subject (earlier sync). The fork's cleanup loop ran to `LENGTH(colors) + 1` (the extra status bar scheme); the resolution took upstream's loop and dropped the `+ 1`, leaking `scheme[LENGTH(colors)]` until fork commit `98bef7a` ("cleanup: free the status bar colour scheme") freed it. |
| 4 | 2025-09-29 | `7c3abae` | upstream | drw.c: drw_scm_free: call free inside | applied | as-is | `e0a2829` | Found by subject (earlier sync). Indentation differences only. |
| 5 | 2026-01-10 | `244fa85` | upstream | dwm: Fix heap buffer overflow in getatomprop | applied | as-is | `94ce97a` | Found by subject (earlier sync). Its `dl > 0` check read bytes_after, not nitems - fixed upstream by row 7. |
| 6 | 2026-01-10 | `85fe518` | upstream | bump version to 6.7 | applied | as-is | `f904139` | Found by subject (earlier sync). config.mk and LICENSE. |
| 7 | 2026-01-16 | `a9aa0d8` | upstream | dwm: Fix getatomprop regression from heap overflow fix | applied | as-is | `1935f08` | Found by subject (earlier sync). Follow-up to row 5. |
| 8 | 2026-01-30 | `f63cde9` | upstream | bump version to 6.8 | applied | as-is | `455b5a8` | Found by subject (earlier sync). config.mk only. |
| 9 | 2026-02-13 | `397d618` | upstream | fix not updating _NET_ACTIVE_WINDOW | applied | as-is | `cbfecb1` | Found by subject (earlier sync). Identical diff. |
| 10 | 2026-02-20 | `5c9f303` | upstream | getstate: fix access type and remove redundant cast | applied | as-is | `1dee689` | Found by subject (earlier sync). Identical diff. |
| 11 | 2026-02-20 | `c3dd6a8` | upstream | more overflow fix in getatomprop() | applied | as-is | `aaba0cf` | Found by subject (earlier sync). Identical diff. |
| 12 | 2026-03-10 | `2bb919e` | upstream | sendmon: resize fullscreen windows to target monitor | applied | as-is | `7025808` | Found by subject (earlier sync). Identical diff. |
| 13 | 2026-03-13 | `44dbc68` | upstream | buttonpress: fix status text click area mismatch | skipped | as-is | - | Already in the code (found by reading buttonpress/drawbar): the fork's status2d/statuscmd buttonpress tests `ev->x > selmon->ww - statusw`, and `statusw` is the width `drawstatusbar()` actually draws (text width without lrpad, plus 2), so the click area already matches the visible text. |
| 14 | 2026-10-16 | `7283c8c` | upstream | check and restrict size hint values | applied | as-is | `96c200b` | Clean cherry-pick into the fork's updatesizehints(). No config change. |
| 15 | 2026-10-16 | `3fdf024` | upstream | ignore malformed ConfigureNotify with width or height <= 0 | applied | as-is | `5137958` | Clean cherry-pick into configurenotify(). |
| 16 | 2026-10-16 | `ce41d34` | upstream | properly NUL terminate ltsymbol | applied | as-is | `26b2d3a` | Conflict in arrangemon(): the fork's per-tag layout loop (taglayouts / layoutalltags) sits above the strncpy; kept the loop and took upstream's NUL-terminating strncpy below it. createmon() hunk clean. |
| 17 | 2026-10-16 | `d587dd6` | upstream | fix a possible memory leak if a list is empty for XmbTextPropertyToTextList | applied | as-is | `92becfc` | Clean cherry-pick into gettextprop(). |
| 18 | 2026-10-16 | `ebfe671` | upstream | check return value of XGetModifierMapping | applied | as-is | `fc13f34` | Clean cherry-pick into updatenumlockmask(). |
| 19 | 2026-10-16 | `1d07715` | upstream | print an error if fork failed (resource / process limits) | applied | as-is | `e225308` | Conflict in spawn()'s declarations: the fork's spawn() has its own locals (argv, shargv, err - the command-not-found notification); kept them and added upstream's `pid_t pid`. The fork-failure check went in cleanly. |
| 20 | 2026-10-16 | `bca7cf2` | upstream | support spawning dmenu with more than 10 monitors | applied | as-is | `8bb73be` | Conflict in config.def.h: the fork's dmenucmd uses its own colour names; took `dmenumon[8]` and kept the fork's dmenucmd line. Mirrored `dmenumon[8]` into config.h (its dmenucmd is unchanged and not bound to a key). dwm.c spawn() hunk clean. |
| 21 | 2026-10-28 | `f08763b` | upstream | setlayout: NUL terminate ltsymbol | applied | as-is | `583a078` | Conflict in setlayout(): the fork's per-tag / all-monitor layout loop (layoutalltags) sits above the strncpy; kept the loop and took upstream's NUL-terminating strncpy below it. |
| 22 | 2026-10-30 | `1563572` | upstream | replace strncpy with snprintf() | applied | as-is | `cf3e00e` | Conflicts in arrangemon() and setlayout() (the fork's per-tag layout loops, as in rows 16 and 21); kept the loops and took upstream's snprintf(). createmon() and gettextprop() hunks clean. No strncpy() left in dwm.c. |

## Special handling

None.

## Flagged for upstream

None.

## Open questions

None.
