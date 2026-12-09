#!/usr/bin/env bash
# space_lib.sh - shared code of space_disks.sh, space_repos.sh, space_home.sh and space_all.sh.
# Sourced, not run.
#
# How the dir sizes are found fast:
# - every root is split SPACE_SPLIT_DEPTH levels down and the dirs there are du'ed in parallel
#   (SPACE_JOBS at a time); the dirs above them get the size of the files right in them (from the
#   same find that lists the split dirs) plus their subdirs' totals, so nothing is read twice
# - du -x stays on the root's filesystem, so mounted drives under a root are skipped
# - space_all.sh du's $HOME once and hands the tree to space_repos.sh / space_home.sh through
#   SPACE_TREE_FILE / SPACE_TREE_ROOTS, so the repos (which live under $HOME) aren't read again
#
# How the top dirs are picked (default, "split" mode):
# the biggest dirs that don't overlap, where a dir is split into its big subdirs: a threshold is
# lowered until there are enough dirs of at least that size which have no subdir that big (a
# build dir, a cache, ...), plus the dirs whose other content (files and smaller subdirs) still
# reaches it, listed as "(rest)". A gitignored dir and a .git dir are listed whole, never split.
# -a ("nested" mode) lists plain biggest first instead, so a dir and its subdirs can all show up.

# byte-wise awk / sort are about twice as fast on the dir trees, and printf's %.1f keeps a dot
export LC_ALL=C

SPACE_TOP_DEFAULT=10
# dirs this many levels under a root are du'ed in parallel
SPACE_SPLIT_DEPTH=2
SPACE_JOBS=$(nproc 2>/dev/null || echo 4)
# each round of the split search lowers the threshold to this fraction
SPACE_RATIO=0.8
GIT_CHECK=${GIT_CHECK:-$HOME/.local/bin/my_scripts/git_check.sh}

if [ -t 1 ]; then
    RESET='\033[0m'
    RED='\033[31m'
    GREEN='\033[32m'
    YELLOW='\033[33m'
    BLUE='\033[34m'
    MAGENTA='\033[35m'
    CYAN='\033[36m'
    DARKGRAY='\033[90m'
    BOLD='\033[1m'
else
    RESET='' RED='' GREEN='' YELLOW='' BLUE='' MAGENTA='' CYAN='' DARKGRAY='' BOLD=''
fi

write_ok()       { echo -e "${GREEN}${1}${RESET}"; }
write_err()      { echo -e "${RED}${1}${RESET}" >&2; }
write_warn()     { echo -e "${YELLOW}${1}${RESET}"; }
write_info()     { echo -e "${CYAN}${1}${RESET}"; }
write_info_alt() { echo -e "${MAGENTA}${1}${RESET}"; }
write_dim()      { echo -e "${DARKGRAY}${1}${RESET}"; }

# Bytes as 1.5G / 300.0M / 12K (1024 based, like du -h and df -h)
human() {
    awk -v b="$1" 'BEGIN { split("B K M G T P", u, " "); i = 1
        while (b >= 1024 && i < 6) { b /= 1024; i++ }
        printf(i == 1 ? "%d%s" : "%.1f%s", b, u[i]) }'
}

# The path with $HOME shown as ~
tilde() { local p=$1; [ "$p" = "$HOME" ] && p='~' || p=${p/#$HOME\//\~/}; printf '%s' "$p"; }

# Checks that $1 is a whole number above 0, else exits
space_check_top() {
    [[ $1 =~ ^[0-9]+$ ]] && (($1 > 0)) || { write_err "not a count above 0: $1"; exit 2; }
}

# Prints "size<TAB>path" (bytes) for every dir under the given roots, roots included, sorted
# biggest first. Roots must be absolute and canonical (realpath). Uses SPACE_TREE_FILE for the
# roots it covers (a root equal to or under one of SPACE_TREE_ROOTS) and du for the rest.
space_tree() {
    local tmp root cached
    tmp=$(mktemp -d) || return 1
    : > "$tmp/cover" ; : > "$tmp/scan"
    for root; do
        cached=false
        if [ -n "$SPACE_TREE_FILE" ] && [ -f "$SPACE_TREE_FILE" ]; then
            while IFS= read -r c; do
                [ -n "$c" ] || continue
                if [ "$root" = "$c" ] || [[ $root == "${c%/}/"* ]]; then cached=true; break; fi
            done <<< "$SPACE_TREE_ROOTS"
        fi
        if $cached; then echo "$root" >> "$tmp/cover"; else echo "$root" >> "$tmp/scan"; fi
    done
    {
        if [ -s "$tmp/cover" ]; then
            # the lines of the cached tree that are a covered root or under one (one regex of
            # all roots is much faster than walking up every path)
            awk -F'\t' -v roots="$tmp/cover" '
                function esc(s) { gsub(/[][\\.^$*+?(){}|]/, "\\\\&", s); return s }
                BEGIN {
                    while ((getline r < roots) > 0) { if (r == "/") all = 1; re = re (re == "" ? "" : "|") esc(r) }
                    re = "^(" re ")(/|$)"
                }
                all || $2 ~ re' "$SPACE_TREE_FILE"
        fi
        if [ -s "$tmp/scan" ]; then
            mapfile -t roots < "$tmp/scan"
            space_du_tree "${roots[@]}"
        fi
    } | LC_ALL=C sort -t$'\t' -k1,1nr
    rm -rf "$tmp"
}

# du of the roots, unsorted, see space_tree
space_du_tree() {
    local tmp root dev
    tmp=$(mktemp -d) || return 1
    : > "$tmp/own" ; : > "$tmp/lower"
    for root; do
        dev=$(stat -c %d -- "$root" 2>/dev/null) || continue
        # one find down to the split depth: the dirs above it get their own size (their inode plus
        # the files right in them, %b is in 512 byte blocks like du), the dirs at it go to du.
        # %D: a mount point under the root has another device, it and what's under it are skipped
        find "$root" -maxdepth "$SPACE_SPLIT_DEPTH" -xdev -printf '%D\t%y\t%d\t%b\t%p\n' 2>/dev/null |
            awk -F'\t' -v dev="$dev" -v depth="$SPACE_SPLIT_DEPTH" -v low="$tmp/lower" '
                function parent(p) { sub(/\/[^\/]*$/, "", p); return p == "" ? "/" : p }
                { p = substr($0, length($1) + length($2) + length($3) + length($4) + 5) }
                $2 == "d" && $1 != dev { next }
                $2 == "d" && $3 == depth { print p >> low; next }
                $2 == "d" { own[p] += $4 * 512; next }
                { own[parent(p)] += $4 * 512 }
                END { for (d in own) print "O\t" own[d] "\t" d }' >> "$tmp/own"
    done
    {
        cat "$tmp/own"
        # F: full du of a dir at the split depth and all its subdirs; du is line buffered so the
        # parallel outputs don't mix within a line
        xargs -d '\n' -r -n 4 -P "$SPACE_JOBS" stdbuf -oL du -x -B1 -- < "$tmp/lower" 2>/dev/null |
            sed 's/^/F\t/'
    } | awk -F'\t' '
        function parent(p) { sub(/\/[^\/]*$/, "", p); return p == "" ? "/" : p }
        $1 == "O" { own[$3] += $2; next }
        $1 == "F" { print $2 "\t" $3; q = parent($3); if (q in own) add[q] += $2; next }
        END {
            # the dirs above the split depth, deepest first, get their subdirs added up
            for (d in own) { s = d; depth[d] = gsub(/\//, "", s) }
            PROCINFO["sorted_in"] = "@val_num_desc"
            for (d in depth) {
                t = own[d] + add[d]
                print t "\t" d
                q = parent(d)
                if (q != d && (q in own)) add[q] += t
            }
        }'
    rm -rf "$tmp"
}

# The repos (parents of .git dirs) in a tree file, one per line
space_tree_repos() {
    awk -F'\t' '$2 ~ /\/\.git$/ { p = $2; sub(/\/\.git$/, "", p); print p }' "$1"
}

# Prints the top-most gitignored dirs of one repo, absolute, one per line
space_ignored_one() {
    git -C "$1" ls-files -z --others --ignored --exclude-standard --directory 2>/dev/null |
        tr '\0' '\n' | awk -v r="$1" '/\/$/ { sub(/\/$/, ""); print r "/" $0; fflush() }'
}
export -f space_ignored_one

# The gitignored dirs of the repos given on stdin (one per line), in parallel
space_ignored_dirs() {
    xargs -d '\n' -r -n 1 -P "$SPACE_JOBS" bash -c 'space_ignored_one "$1"' _
}

# Picks the top dirs. Args: tree file (sorted, see space_tree), roots file, repos file,
# ignored-dirs file, top count, mode (split or nested).
# First line: "#summary<TAB>total<TAB>ignored<TAB>gitdata<TAB>dirs<TAB>repos<TAB>threshold", then
# one line per dir, biggest first: size, kind (full / rest), path, class (git / repo / ignored /
# inrepo / none), its repo, ignored dirs inside (bytes), repos inside.
space_select() {
    local tree=$1 roots=$2 repos=$3 ignored=$4 top=$5 mode=$6
    awk -F'\t' -v top="$top" -v mode="$mode" -v ratio="$SPACE_RATIO" -v OFS='\t' '
        function parent(p) { sub(/\/[^\/]*$/, "", p); return p == "" ? "/" : p }
        # 1 if the dir is inside (or is) a dir that is listed whole
        function inatom(q,   r) {
            if (q in memo) return memo[q]
            if (q in atom) r = 1
            else if ((q in stop) || q == "/") r = 0
            else r = inatom(parent(q))
            return memo[q] = r
        }
        FILENAME == ARGV[1] { sroot[$0] = 1; stop[$0] = 1; next }
        FILENAME == ARGV[2] { if ($0 != "") isrepo[$0] = 1; next }
        FILENAME == ARGV[3] { if ($0 != "") ign[$0] = 1; next }
        FNR == 1 && FILENAME == ARGV[4] {
            # a dir holding a repo (or being one) is never listed whole, so its repo can be split
            for (r in isrepo) {
                stop[r] = 1; keep[r] = 1; q = r
                while (q != "/" && !(q in sroot)) { q = parent(q); keep[q] = 1 }
            }
            for (d in ign) if (!(d in keep)) atom[d] = 1
        }
        FILENAME == ARGV[4] {
            p = $2
            if (p ~ /\/\.git$/) { atom[p] = 1; gitd[p] = 1 }
            if (mode == "split" && !(p in sroot) && inatom(parent(p))) next
            n++; sz[n] = $1; pth[n] = p; id[p] = n
            if (p in sroot) total += $1
            if (p in gitd) gitsum += $1
            next
        }
        # walks up to the root, adding v to every ancestor of dir index i
        function up(i, arr, v,   q) {
            q = pth[i]
            while (!(q in sroot) && q != "/") { q = parent(q); if (q in id) arr[id[q]] += v; else break }
        }
        function classify(p,   q) {
            if (p ~ /\/\.git(\/|$)/) { crepo = ""; return "git" }
            if (p in isrepo) { crepo = p; return "repo" }
            q = p; cign = 0
            while (1) {
                if (q in ign) cign = 1
                if (q in isrepo) { crepo = q; return cign ? "ignored" : "inrepo" }
                if ((q in sroot) && !(q in isrepo)) break
                if (q == "/") break
                q = parent(q)
            }
            crepo = ""; return "none"
        }
        function emit(i, size, kind, ii, rr) {
            cls = classify(pth[i])
            # "-" for no repo: read with a tab IFS would merge an empty field away
            print size, kind, pth[i], cls, crepo == "" ? "-" : crepo, ii, rr
        }
        # rounds of the split search; collect: print the dirs found
        function pass(S, collect,   i, c, rem) {
            delete bs; delete bi; delete br
            for (i = 1; i <= n && sz[i] >= S; i++)
                if (pi[i]) {
                    bs[pi[i]] += sz[i]
                    bi[pi[i]] += ignin[i] + ((pth[i] in atom) && !(pth[i] in gitd) ? sz[i] : 0)
                    br[pi[i]] += repin[i] + (pth[i] in isrepo)
                }
            c = 0
            for (i = 1; i <= n && sz[i] >= S; i++) {
                rem = sz[i] - bs[i]
                # the rest of a root that is not a repo is just "everything else": left out
                if (bs[i] > 0 && (pth[i] in sroot) && !(pth[i] in isrepo)) continue
                if (rem >= S) {
                    c++
                    if (collect) emit(i, rem, bs[i] > 0 ? "rest" : "full", ignin[i] - bi[i], repin[i] - br[i])
                }
            }
            return c
        }
        END {
            for (i = 1; i <= n; i++) {
                q = parent(pth[i])
                pi[i] = (!(pth[i] in sroot) && (q in id)) ? id[q] : 0
                if ((pth[i] in atom) && !(pth[i] in gitd)) { ignsum += sz[i]; up(i, ignin, sz[i]) }
                if (pth[i] in isrepo) { nrepos++; up(i, repin, 1) }
            }
            S = 0
            if (mode == "nested") {
                printf "#summary\t%d\t%d\t%d\t%d\t%d\t0\n", total, ignsum, gitsum, n, nrepos
                c = 0
                for (i = 1; i <= n && c < top; i++)
                    if (!(pth[i] in sroot)) { c++; emit(i, sz[i], "full", ignin[i], repin[i]) }
                exit
            }
            S = sz[1]
            while (S > 1 && pass(S, 0) < top) S = int(S * ratio)
            printf "#summary\t%d\t%d\t%d\t%d\t%d\t%d\n", total, ignsum, gitsum, n, nrepos, S
            pass(S, 1)
        }' "$roots" "$repos" "$ignored" "$tree" | {
        IFS= read -r summary; printf '%s\n' "$summary"
        LC_ALL=C sort -t$'\t' -k1,1nr | head -n "$top"
    }
}

# Prints the table of space_select's output (on stdin). Arg: header text.
space_print() {
    local header=$1 summary tag total ignsum gitsum ndirs nrepos thr
    local size kind path cls repo ignin repin status color note label rel i=0 listed=0
    IFS=$'\t' read -r tag total ignsum gitsum ndirs nrepos thr
    printf "%b%s%b\n" "$BOLD$BLUE" "$header" "$RESET"
    summary="total $(human "$total")"
    ((ignsum > 0)) && summary+=", $(human "$ignsum") gitignored"
    ((gitsum > 0)) && summary+=", $(human "$gitsum") in .git dirs"
    ((nrepos > 0)) && summary+=", $nrepos repos"
    write_dim "  $summary"
    ((thr > 0)) && write_dim "  (big dirs split into their subdirs of $(human "$thr") or more)"
    while IFS=$'\t' read -r size kind path cls repo ignin repin; do
        i=$((i + 1)) listed=$((listed + size))
        case $cls in
            git)     status='git data'  color=$CYAN ;;
            repo)    status='repo'      color=$BLUE ;;
            ignored) status='ignored'   color=$YELLOW ;;
            none)    status='no repo'   color=$DARKGRAY ;;
            inrepo)
                rel=${path#"$repo"/}
                if [ -n "$(git -C "$repo" ls-files -z -- "$rel" 2>/dev/null | head -c1)" ]; then
                    status='tracked' color=$GREEN
                else
                    status='untracked' color=$MAGENTA
                fi ;;
        esac
        label=$(tilde "$path")
        [ "$kind" = rest ] && label+=" (rest: files + smaller subdirs)"
        note=''
        ((ignin > 0)) && [ "$cls" != ignored ] && note+="$(human "$ignin") gitignored inside"
        ((repin > 0)) && note+="${note:+, }$repin repo$( ((repin > 1)) && echo s) inside"
        printf "  %2d  %b%8s%b  %b%-10s%b %s" "$i" "$BOLD" "$(human "$size")" "$RESET" "$color" "$status" "$RESET" "$label"
        [ -n "$note" ] && printf "  %b(%s)%b" "$DARKGRAY" "$note" "$RESET"
        printf '\n'
    done
    if ((i == 0)); then
        write_warn "  no dirs found"
    elif ((thr > 0 && total > listed)); then
        write_dim "  listed: $(human "$listed") of $(human "$total"), the other $(human $((total - listed))) is in smaller dirs and files"
    fi
}
