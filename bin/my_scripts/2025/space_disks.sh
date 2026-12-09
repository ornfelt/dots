#!/usr/bin/env bash
# space_disks.sh - the disks of this PC (internal, USB, ...) with their partitions, and for every
# mounted filesystem its total size, free space and how full it is; network / fuse mounts too.
# Unmounted partitions are listed with their size only (free space needs a mount).
#
#   space_disks.sh [-c]
#
#   -c, --show-cmd  print shell commands giving the same info instead of running
#   -h, --help      show this help
#
# Usage examples:
# all disks and mounts:
#   space_disks.sh
# the plain commands giving the same info:
#   space_disks.sh -c
#
# One-liners for the same info:
#   lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL,TRAN,ROTA      # disks, partitions, where mounted (ROTA 1 = HDD)
#   df -hT -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x overlay  # size / used / free per mounted fs
#   df -h --total -x tmpfs -x devtmpfs -x efivarfs | tail -1        # all mounted together
#   lsblk -dno NAME,SIZE,MODEL                                      # just the disks
#   findmnt -D                                                      # df with the device and fs type
#   swapon --show                                                   # swap size and use

source "$(dirname "$(readlink -f "$0")")/space_lib.sh"

usage() { sed -n '3,/^$/s/^# \{0,1\}//p' "$0"; }

# pseudo / in-memory filesystems that aren't storage
DF_EXCLUDE=(tmpfs devtmpfs efivarfs squashfs overlay ramfs)
BAR_WIDTH=20
WARN_PCT=75
FULL_PCT=90

show_cmd=false
for arg; do
    case ${arg,,} in
        -h|--help|help) usage; exit 0 ;;
        -c|--show-cmd) show_cmd=true ;;
        *) write_err "unknown option: $arg"; usage >&2; exit 2 ;;
    esac
done

df_x=$(printf ' -x %s' "${DF_EXCLUDE[@]}")
if $show_cmd; then
    write_dim "# $(basename "$0")"
    echo "lsblk -e 7 -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL,TRAN,ROTA"
    echo "df -hT$df_x"
    echo "df -h --total$df_x | tail -1"
    echo "swapon --show"
    exit 0
fi

# df: per mount point its source, type, size, used and free (bytes)
declare -A df_src df_size df_used df_avail shown
while read -r src fstype size used avail target; do
    df_src[$target]=$src df_size[$target]=$size df_used[$target]=$used df_avail[$target]=$avail
done < <(df -B1 --output=source,fstype,size,used,avail,target $df_x 2>/dev/null | tail -n +2)

# swap use per device, bytes (/proc/swaps is in KiB)
declare -A swap_used
while read -r dev _ _ used _; do
    swap_used[$dev]=$((used * 1024))
done < <(tail -n +2 /proc/swaps 2>/dev/null)

# "18.1G free of 453.8G  [####----]  96%" for a mount point, colored by how full it is
usage_line() {
    local t=$1 used=${df_used[$1]} avail=${df_avail[$1]} pct color filled bar
    # like df: used / (used + free), the root-reserved blocks don't count as free
    pct=$(( (used + avail) > 0 ? (100 * used + used + avail - 1) / (used + avail) : 0 ))
    color=$GREEN; ((pct >= WARN_PCT)) && color=$YELLOW; ((pct >= FULL_PCT)) && color=$RED
    filled=$(( pct * BAR_WIDTH / 100 ))
    bar=$(printf "%${filled}s" '' | tr ' ' '#')$(printf "%$((BAR_WIDTH - filled))s" '' | tr ' ' '-')
    printf "%b%8s%b free of %8s  %b[%s] %3d%%%b" "$BOLD" "$(human "$avail")" "$RESET" \
        "$(human "${df_size[$t]}")" "$color" "$bar" "$pct" "$RESET"
}

# one lsblk -P line into the assoc array f (values decoded from lsblk's \xNN escapes)
parse_pairs() {
    local line=$1 re='^ *([A-Z:-]+)="([^"]*)"(.*)$'
    f=()
    while [[ $line =~ $re ]]; do
        f[${BASH_REMATCH[1]}]=$(printf '%b' "${BASH_REMATCH[2]}")
        line=${BASH_REMATCH[3]}
    done
}

printf "%bDisks%b\n" "$BOLD$BLUE" "$RESET"
declare -A f depth
ndisks=0
while IFS= read -r line; do
    parse_pairs "$line"
    name=${f[NAME]} type=${f[TYPE]} parent=${f[PKNAME]} mnt=${f[MOUNTPOINT]}
    case $type in loop|rom) continue ;; esac
    [[ $name == /dev/zram* || $name == /dev/ram* ]] && continue
    if [ -z "$parent" ]; then
        depth[$name]=0
        ndisks=$((ndisks + 1))
        kind=SSD; [ "${f[ROTA]}" = 1 ] && kind=HDD
        [ "${f[TRAN]}" = usb ] && kind="USB $kind"
        [ "${f[TRAN]}" = nvme ] && kind="NVMe $kind"
        [ "${f[RM]}" = 1 ] && kind+=", removable"
        printf "\n  %b%-14s%b %b%8s%b  %b%s%b  %s\n" "$CYAN$BOLD" "${name#/dev/}" "$RESET" "$BOLD" \
            "$(human "${f[SIZE]}")" "$RESET" "$MAGENTA" "$kind" "$RESET" "${f[MODEL]}"
    else
        depth[$name]=$(( ${depth[$parent]:-0} + 1 ))
    fi
    [ -z "$parent" ] && [ -z "$mnt" ] && continue
    indent=$(printf "%$(( depth[$name] * 2 + 2 ))s" '')
    label=${name#/dev/}; [ -n "$parent" ] || label=''
    [ -n "${f[LABEL]}" ] && label+=" (${f[LABEL]})"
    if [ -n "$parent" ]; then
        printf "%s%-$(( 16 - depth[$name] * 2 ))s %-6s %8s  " "$indent" "$label" "${f[FSTYPE]:--}" "$(human "${f[SIZE]}")"
    else
        printf "%s%-$(( 16 - depth[$name] * 2 ))s %-6s %8s  " "$indent" "(whole disk)" "${f[FSTYPE]:--}" "$(human "${f[SIZE]}")"
    fi
    if [ "$mnt" = '[SWAP]' ]; then
        printf "%-14s %b%8s%b used\n" "[SWAP]" "$BOLD" "$(human "${swap_used[$name]:-0}")" "$RESET"
    elif [ -n "$mnt" ] && [ -n "${df_size[$mnt]}" ]; then
        shown[$mnt]=1
        printf "%-14s %s\n" "$mnt" "$(usage_line "$mnt")"
    elif [ -n "$mnt" ]; then
        printf "%s\n" "$mnt"
    else
        printf "%bnot mounted%b\n" "$DARKGRAY" "$RESET"
    fi
done < <(lsblk -P -b -p -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINT,MODEL,TRAN,ROTA,RM,PKNAME,LABEL 2>/dev/null)
((ndisks == 0)) && write_warn "  no disks found (lsblk)"

# mounts that aren't on a listed partition: network shares, sshfs, other fuse mounts, ...
others=()
for t in "${!df_src[@]}"; do [ -z "${shown[$t]}" ] && others+=("$t"); done
if ((${#others[@]} > 0)); then
    printf "\n%bOther mounts%b\n" "$BOLD$BLUE" "$RESET"
    while IFS= read -r t; do
        shown[$t]=1
        printf "  %-30s %-14s %s\n" "${df_src[$t]}" "$t" "$(usage_line "$t")"
    done < <(printf '%s\n' "${others[@]}" | sort)
fi

# totals over the mounted filesystems, a source mounted twice (bind mounts, btrfs subvolumes)
# counted once
declare -A seen_src
tsize=0 tused=0 tavail=0
for t in "${!shown[@]}"; do
    s=${df_src[$t]}
    [ -n "${seen_src[$s]}" ] && continue
    seen_src[$s]=1
    tsize=$((tsize + df_size[$t])) tused=$((tused + df_used[$t])) tavail=$((tavail + df_avail[$t]))
done
if ((tsize > 0)); then
    pct=$(( (100 * tused + tused + tavail - 1) / (tused + tavail) ))
    printf "\n%bAll mounted: %s free of %s, %s used (%d%%)%b\n" "$BOLD" "$(human "$tavail")" \
        "$(human "$tsize")" "$(human "$tused")" "$pct" "$RESET"
fi
