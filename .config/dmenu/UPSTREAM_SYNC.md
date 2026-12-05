# dmenu upstream sync ledger

Maintained by the `dmenu-upstream-sync` skill. A hint, not the source of truth - the code is.

Upstream: <https://git.suckless.org/dmenu>, `upstream/master`.
Fork point: `86f0b51` - remove extra newline (2024-10-30)
High-water mark: `bfb0716` `getline: add check for len > 0` (every row up to and including this one is decided)
Upstream HEAD when last checked: `bfb0716` `getline: add check for len > 0` (2026-12-05)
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
| 1 | 2025-03-17 | `b1e217b` | upstream | XUngrabKeyboard() instead of XUngrabKey() | applied | as-is | `2d12c13` | Earlier sync, found by subject at setup. Landed with spaces for indentation; tabs restored later by `e425cd7`. |
| 2 | 2025-08-09 | `d893c63` | upstream | bump version to 5.4 | applied | as-is | `53d5485` | Earlier sync, found by subject at setup. Identical diff. |
| 3 | 2025-09-27 | `77f96d7` | upstream | cleanup schemes and colors | applied | as-is | `a10d984` | Earlier sync, found by subject at setup. Same change, spaces for indentation at the time (tabs restored by `e425cd7`). |
| 4 | 2025-09-29 | `8b48986` | upstream | drw.c: drw_scm_free: call free inside | applied | as-is | `f9bc228` | Earlier sync, found by subject at setup. Same change, spaces for indentation at the time (tabs restored by `e425cd7`). |
| 5 | 2026-01-30 | `7175c48` | upstream | add -of and -ob arguments for outline colors options for multi-selection | applied | as-is | `3b702e5` | Earlier sync, found by subject at setup. Identical diff (dmenu.c, dmenu.1). |
| 6 | 2026-09-13 | `5453bb6` | upstream | fix crash with long prompt and pressing the end key in horizontal mode | applied | as-is | `bd26bdc` | Earlier sync, found by subject at setup. Identical diff. |
| 7 | 2026-09-13 | `0785a28` | upstream | fix out-of-bounds read of the Xinerama screen array with no screens | applied | as-is | `1c25e8d` | Earlier sync, found by subject at setup. Identical diff. |
| 8 | 2026-09-13 | `61e0072` | upstream | keypress, check if len > 0 just in case before reading buf | applied | as-is | `9a1c925` | Earlier sync, found by subject at setup. Identical diff. |
| 9 | 2026-10-16 | `8627d0c` | upstream | check return value of XCreateIC() | applied | as-is | `89b8673` | Clean cherry-pick into `setup()`. |
| 10 | 2026-10-27 | `7c0334d` | upstream | check integer overflow for multiplication before realloc | applied | as-is | `7bf4c92` | Clean cherry-pick; lands in the fork's `readstdin()`, which reads with `getdelim(..., sep, ...)` instead of `getline()`. |
| 11 | 2026-10-27 | `bfb0716` | upstream | getline: add check for len > 0 | applied | as-is | `2089d10` | Conflict in `readstdin()`: the fork strips `sep` (not `'\n'`) with `line[--len]` and trims trailing newlines for `-sep`. Kept the fork's lines and added `len > 0 &&` to the `sep` check; the fork's newline-trimming loop already checks `len > 0`. |

## Special handling

None.

## Flagged for upstream

None.

## Open questions

None.
