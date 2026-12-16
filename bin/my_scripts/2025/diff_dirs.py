#!/usr/bin/env python3
# See also pc_datasync.py ({my_notes_path}/scripts/bg): `diff <item> hdd:<a> hdd:<b>` compares one item it tracks between two HDDs (even on two PCs); this script compares whole trees.
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime

# ANSI colors + log helpers
C_OK    = "\033[32m"   # green
C_ERR   = "\033[31m"   # red
C_WARN  = "\033[33m"   # darkyellow-ish
C_INFO  = "\033[36m"   # cyan
C_RESET = "\033[0m"

# Hard-coded dirs to compare

#dir1 = "/media2/my_files/my_docs"
#dir2 = "/media/my_files/my_docs"

#dir1 = "/home/jonas/Downloads/yt/test/dir1"
#dir2 = "/home/jonas/Downloads/yt/test/dir2"

#dir1 = "/media2/Movies"
#dir2 = "/media/Movies"

#dir1 = "/media2/2025/mpq"
#dir2 = "/media/2025/mpq"

#dir1 = "/media2/my_files"
#dir2 = "/media/my_files"

#dir1 = "/media2/2024"
#dir2 = "/media/2024"

#dir1 = "/media2/2025"
#dir2 = "/media/2025"

dir1 = "/media2"
dir2 = "/media"

# Log file
target_log = "diff_check_py.log"

# Toggle for ignoring paths
IGNORE_PATH_FILTERS = True  # set to False to disable all ignoring

# Paths that cause "starts with" skip
IGNORE_PREFIXES = [
    "$RECYCLE.BIN/",
    "2024/wow/",
    ".Trash-1000/",
    "System Volume Information/",
    "2tb/",
    "4tb/",
]

# Paths that cause "contains" skip
IGNORE_CONTAINS = [
    "node_modules/",
    "llama2.c/.git",
    "llama3.2.c/.git",
    "torchless/.git",
    "llama2.c/build",
    "llama3.2.c/build",
    "torchless/build",
    "__pycache__/",
    ".git/",
    "build/",
]

# Paths that cause "equals" skip
IGNORE_EQUALS = [
    #"Movies",
    #"recordings",
    "Magician Launcher.app",
    "Magician Launcher.exe",
    "RootCA.crt",
    "Program.puml",
    "SamsungPortableSSD_Setup_Mac_1.0.pkg",
    "SamsungPortableSSD_Setup_Win_1.0.exe",
    "Samsung Portable SSD SW for Android.txt",
]

# Whitelisted paths: these are expected differences and will be printed in a
# non-bad color (cyan) instead of red.  Matches exact path or anything under it.
WHITELIST_PATHS = [
    "Install Western Digital Software for Mac.dmg",
    "Install Western Digital Software for Windows.exe",
    "Movies/Series/Anime/Boku No Hero Academia - My Hero Academia",
    "Movies/Series/Anime/Kimetsu no Yaiba - Demon Slayer",
    "Movies/Series/Anime/made_in_abyss",
    "Movies/Series/Anime/Naruto",
    "Movies/Series/Anime/Re Zero - kara Hajimeru Isekai Seikatsu - Starting Life in Another World",
    "Movies/Series/Anime/Shingeki no Kyojin - Attack on Titan",
    "Movies/Series/Anime/Vinland Saga",
    "my_files/my_docs/ai/models/llama3.2.c/data",
    "my_files/my_docs/ai/models/llama3.2.c/out/cs",
    "my_files/my_docs/ai/models/llama3.2.c/pcre.h",
    "my_files/my_docs/ai/models/llama3.2.c/run.exe",
    "my_files/my_docs/ai/models/llama3.2.c/run.obj",
    "my_files/my_docs/ai/models/llama3.2.c/win.obj",
    "my_files/my_docs/ai/models/llama3.2.c/out/Llama3.2-3B.bin",
    "my_files/my_docs/ai/models/llama3.2.c/out/Llama3.2-3B-Instruct.bin",
    "my_files/my_docs/ai/models/torchless",
    "p",
    "p2",
]


# The ignore lists above, precomputed so each check is a single C-level call
# (should_skip_path runs for every one of the ~1M entries per dir)
_PREFIX_STARTS = tuple(IGNORE_PREFIXES)
# If prefix ends with "/", also skip the directory name itself (without "/")
_PREFIX_DIRS = frozenset(p[:-1] for p in IGNORE_PREFIXES if p.endswith("/"))
_CONTAINS_RE = re.compile("|".join(map(re.escape, IGNORE_CONTAINS))) if IGNORE_CONTAINS else None
_EQUALS = frozenset(IGNORE_EQUALS)
_EQUALS_CHILDREN = tuple(p + "/" for p in IGNORE_EQUALS)


def should_skip_path(path: str) -> bool:
    """
    Return True if this relative path should be ignored,
    following the same rules as the bash version.
    """
    if not IGNORE_PATH_FILTERS:
        return False

    # starts with prefixes
    if path.startswith(_PREFIX_STARTS) or path in _PREFIX_DIRS:
        return True

    # contains substrings
    if _CONTAINS_RE is not None and _CONTAINS_RE.search(path):
        return True

    # equals specific names (and anything under them)
    if path in _EQUALS or path.startswith(_EQUALS_CHILDREN):
        return True

    return False


def is_whitelisted(path: str) -> bool:
    """Return True if path matches a whitelisted entry (exact or child of)."""
    for w in WHITELIST_PATHS:
        if path == w or path.startswith(w + "/"):
            return True
    return False


def collect_paths(base_dir: str) -> tuple[set[str], int]:
    """
    Recursively walk base_dir and collect relative paths (dirs + files),
    skipping ignored paths and pruning ignored directories.
    Like os.walk (and find): symlinked dirs are listed but not followed, and
    unreadable dirs are listed without their contents.
    Returns the paths and the number of dirs that could not be read.
    """
    paths: set[str] = set()
    unreadable = 0
    add = paths.add
    skip = should_skip_path
    # (absolute dir, its relative path + "/", or "" for base_dir)
    stack = [(base_dir, "")]

    while stack:
        current, rel_prefix = stack.pop()
        try:
            with os.scandir(current) as it:
                entries = list(it)
        except OSError:
            unreadable += 1
            continue

        for entry in entries:
            rel_path = rel_prefix + entry.name
            if skip(rel_path):
                # prune ignored dirs from traversal
                continue
            add(rel_path)
            try:
                is_dir = entry.is_dir(follow_symlinks=False)
            except OSError:
                is_dir = False
            if is_dir:
                stack.append((entry.path, rel_path + "/"))

    return paths, unreadable


def compress_paths(paths: list[str]) -> list[str]:
    """
    Mimic the awk "top-level only" logic:
    - For each path, if it is a subpath of any already-added path (prev + "/"),
      then skip it. Each parent is looked up in a set, so this stays linear.
    """
    result: list[str] = []
    kept: set[str] = set()
    for p in sorted(paths):
        skip = False
        idx = p.find("/")
        while idx != -1:
            if p[:idx] in kept:
                skip = True
                break
            idx = p.find("/", idx + 1)
        if not skip:
            result.append(p)
            kept.add(p)
    return result


def format_ms(ms: int) -> str:
    sec = ms // 1000
    rem = ms % 1000
    return f"{sec}.{rem:03d} seconds ({ms} ms)"


def main() -> None:
    script_start = time.perf_counter()

    # Names that are not valid UTF-8 are printed as their raw bytes (like the
    # bash version) instead of raising UnicodeEncodeError
    sys.stdout.reconfigure(errors="surrogateescape")

    # Open log file (truncate)
    with open(target_log, "w", encoding="utf-8", errors="surrogateescape") as log_file:

        def log(msg: str = "", color: str = "") -> None:
            if color:
                print(f"{color}{msg}{C_RESET}")
                log_file.write(f"{color}{msg}{C_RESET}\n")
            else:
                print(msg)
                log_file.write(msg + "\n")
            log_file.flush()

        log(f"Comparison started at {datetime.now().isoformat(sep=' ', timespec='seconds')}", C_INFO)
        log(f"Comparing {dir1} <-> {dir2}", C_INFO)

        for d in (dir1, dir2):
            if not os.path.isdir(d):
                log(f"Directory not found: {d}", C_ERR)
                sys.exit(1)

        # Listing / "find" phase - both dirs at once (they are usually on
        # different drives, and scandir releases the GIL while it waits)
        find_start = time.perf_counter()
        with ThreadPoolExecutor(max_workers=2) as pool:
            future1 = pool.submit(collect_paths, dir1)
            future2 = pool.submit(collect_paths, dir2)
            set1, unreadable1 = future1.result()
            set2, unreadable2 = future2.result()
        find_end = time.perf_counter()

        for d, unreadable in ((dir1, unreadable1), (dir2, unreadable2)):
            if unreadable:
                log(f"Some entries under {d} could not be read (unreadable dirs are listed without their contents)", C_WARN)

        find_elapsed_ms = int((find_end - find_start) * 1000)
        log()
        log(f"Listing phase (walk) took {format_ms(find_elapsed_ms)}", C_INFO)
        log()

        # Compute diffs
        missing_in_2 = sorted(set1 - set2)
        missing_in_1 = sorted(set2 - set1)

        # Counters for summary
        count_unexpected = 0
        count_whitelisted = 0

        if not missing_in_2 and not missing_in_1:
            log("[ok] Both directories contain the same files and directories.", C_OK)
        else:
            if missing_in_2:
                log(f"Entries in {dir1} missing in {dir2}:", C_WARN)
                for p in compress_paths(missing_in_2):
                    if is_whitelisted(p):
                        log(f"  {p}  (whitelisted)", C_INFO)
                        count_whitelisted += 1
                    else:
                        log(f"  {p}", C_ERR)
                        count_unexpected += 1

            if missing_in_1:
                log(f"Entries in {dir2} missing in {dir1}:", C_WARN)
                for p in compress_paths(missing_in_1):
                    if is_whitelisted(p):
                        log(f"  {p}  (whitelisted)", C_INFO)
                        count_whitelisted += 1
                    else:
                        log(f"  {p}", C_ERR)
                        count_unexpected += 1

        # Print difference summary
        log()
        if count_unexpected == 0 and count_whitelisted == 0:
            log("[ok] No differences found.", C_OK)
        elif count_unexpected == 0:
            log(f"[ok] All differences are whitelisted ({count_whitelisted} whitelisted).", C_OK)
        else:
            log(f"[!!] {count_unexpected} unexpected difference(s) found ({count_whitelisted} whitelisted).", C_ERR)

        # Total runtime
        script_end = time.perf_counter()
        total_elapsed_ms = int((script_end - script_start) * 1000)
        log()
        log(f"Total runtime: {format_ms(total_elapsed_ms)}", C_INFO)


if __name__ == "__main__":
    main()
