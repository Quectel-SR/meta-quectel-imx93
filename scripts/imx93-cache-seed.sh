#!/bin/bash
#
# Seed the BSP's DL_DIR from the shared i.MX93 cache, or release it again.
#
# Usage: imx93-cache-seed.sh <shared-cache> <downloads-directory>
#        imx93-cache-seed.sh --release <shared-cache> <downloads-directory>
#
# Seeding (the shared cache is readable):
#   downloads/  regular files, uninative/ included, are symlinked into DL_DIR.
#               Their .done stamps are copied because BitBake rewrites them.
#   git2/       every bare repository becomes a private mirror in DL_DIR/git2,
#               made with "git clone --mirror --shared". The mirror belongs to
#               the current user, so Git's ownership check never fires and
#               BitBake can fetch new commits into it. Its objects are borrowed
#               from the shared repository through objects/info/alternates.
#   The shared cache is only read. Its repositories must only ever grow:
#   pruning, "git gc --prune" or re-cloning them drops objects that private
#   mirrors still borrow.
#
# Releasing (--release, the shared cache is missing or unreadable):
#   symlinks into <shared-cache>/downloads that no longer resolve are removed
#   together with their .done stamps, and so are private mirrors whose
#   alternates cannot be read. BitBake then fetches those again from PREMIRRORS
#   or upstream.
#
# Entries that cannot be seeded are reported and skipped. BitBake fetches
# whatever is not seeded, so this script never blocks a build.

label="i.MX93 cache"

release=0
if [ "${1:-}" = "--release" ]; then
    release=1
    shift
fi
if [ "$#" -ne 2 ]; then
    echo "Usage: $0 [--release] <shared-cache> <downloads-directory>" >&2
    exit 2
fi
shared=$1
downloads=$2

warnings=0
warn() {
    echo "$label: warning: $*" >&2
    warnings=$((warnings + 1))
}

# A mirror is usable when every object directory named in its alternates file
# can be read. A mirror without alternates is self-contained.
alternates_ok() {
    local file=$1/objects/info/alternates dir
    [ -e "$file" ] || return 0
    [ -r "$file" ] || return 1
    while IFS= read -r dir || [ -n "$dir" ]; do
        case "$dir" in
            '' | '#'*) continue ;;
            /*) ;;
            *) dir=$1/objects/$dir ;;
        esac
        if [ ! -d "$dir" ] || [ ! -r "$dir" ] || [ ! -x "$dir" ]; then
            return 1
        fi
        if [ -d "$dir/pack" ] && { [ ! -r "$dir/pack" ] || [ ! -x "$dir/pack" ]; }; then
            return 1
        fi
    done < "$file"
    return 0
}

removed=0
prune_mirrors() {
    local repo
    for repo in "$downloads"/git2/*; do
        [ -d "$repo" ] && [ ! -L "$repo" ] || continue
        alternates_ok "$repo" && continue
        if rm -rf -- "$repo" && rm -f -- "$repo.done"; then
            removed=$((removed + 1))
        else
            warn "cannot remove $repo, its shared objects are unreachable"
        fi
    done
}

if [ "$release" = 1 ]; then
    [ -d "$downloads" ] || exit 0
    unlinked=0
    while IFS= read -r -d '' link; do
        [ -e "$link" ] && continue
        rm -f -- "$link" "$link.done"
        unlinked=$((unlinked + 1))
    done < <(find "$downloads" -path "$downloads/git2" -prune -o \
        -type l -lname "$shared/downloads/*" -print0 2>/dev/null)
    prune_mirrors
    if [ "$unlinked" -gt 0 ] || [ "$removed" -gt 0 ]; then
        echo "$label: dropped $unlinked download link(s) and $removed Git mirror(s) that depended on $shared"
    fi
    exit 0
fi

for dir in downloads git2 sstate; do
    if [ ! -d "$shared/$dir" ] || [ ! -r "$shared/$dir" ] || [ ! -x "$shared/$dir" ]; then
        echo "error: shared cache is missing or cannot read $shared/$dir" >&2
        exit 1
    fi
done
if ! mkdir -p "$downloads/git2"; then
    echo "error: cannot create $downloads/git2" >&2
    exit 1
fi
echo "$label: seeding $downloads from $shared"

linked=0
seed_download() {
    local source=$1 dest=$2 stamp_was_link=0
    case "${source##*/}" in
        *.done | *.lock | *.tmp) return ;;
    esac
    # Links left dangling by an interrupted fetch or a moved share are redone.
    if [ -L "$dest" ] && [ ! -e "$dest" ]; then
        rm -f -- "$dest" "$dest.done"
    fi
    # BitBake rewrites donestamps, so a stamp must be a local file.
    if [ -L "$dest.done" ]; then
        rm -f -- "$dest.done"
        stamp_was_link=1
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        if [ "$stamp_was_link" = 1 ] && [ -f "$source.done" ] &&
            [ "$(readlink "$dest")" = "$source" ]; then
            cp "$source.done" "$dest.done" || warn "cannot copy $source.done"
        fi
        return
    fi
    if [ ! -r "$source" ]; then
        warn "cannot read $source"
        return
    fi
    if ! mkdir -p "${dest%/*}" || ! ln -s "$source" "$dest"; then
        warn "cannot link $dest"
        return
    fi
    linked=$((linked + 1))
    if [ -f "$source.done" ] && [ ! -e "$dest.done" ]; then
        cp "$source.done" "$dest.done" || warn "cannot copy $source.done"
    fi
}

for source in "$shared"/downloads/*; do
    [ -f "$source" ] || continue
    seed_download "$source" "$downloads/${source##*/}"
done

shopt -s nullglob globstar
for source in "$shared"/downloads/uninative/**/*; do
    [ -f "$source" ] || continue
    seed_download "$source" "$downloads/${source#"$shared/downloads/"}"
done
shopt -u nullglob globstar

prune_mirrors

seeded=0
staging=
trap 'if [ -n "$staging" ]; then rm -rf -- "$staging"; fi' EXIT
for source in "$shared"/git2/*; do
    [ -d "$source" ] || continue
    if [ ! -r "$source" ] || [ ! -x "$source" ]; then
        warn "cannot read $source"
        continue
    fi
    [ -f "$source/HEAD" ] && [ -d "$source/objects" ] || continue
    dest=$downloads/git2/${source##*/}
    if [ -L "$dest.done" ]; then
        rm -f -- "$dest.done"
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        if [ -L "$dest" ] || [ ! -d "$dest" ] ||
            [ "$(git --git-dir="$dest" rev-parse --is-bare-repository 2>/dev/null)" != true ]; then
            warn "not a bare Git repository, left to BitBake: $dest"
        fi
        continue
    fi
    if ! staging=$(mktemp -d "$downloads/git2/.seed.XXXXXXXX"); then
        warn "cannot create a staging directory in $downloads/git2"
        break
    fi
    # Only the source repository is trusted, through a throw-away global config.
    if git config --file "$staging/gitconfig" safe.directory "$source" &&
        GIT_CONFIG_GLOBAL="$staging/gitconfig" git clone --quiet --mirror --shared \
            "$source" "$staging/repo" 2> "$staging/log" &&
        mv -T -n "$staging/repo" "$dest" && [ ! -e "$staging/repo" ]; then
        seeded=$((seeded + 1))
        if [ -f "$source.done" ] && [ ! -e "$dest.done" ]; then
            cp "$source.done" "$dest.done" || warn "cannot copy $source.done"
        fi
    else
        warn "cannot seed $dest: $(tail -n 1 "$staging/log" 2>/dev/null)"
    fi
    rm -rf -- "$staging"
    staging=
done

summary="$label: linked $linked downloads and seeded $seeded private Git mirrors"
if [ "$removed" -gt 0 ]; then
    summary="$summary, dropped $removed mirror(s) with unreachable shared objects"
fi
if [ "$warnings" -gt 0 ]; then
    summary="$summary, $warnings warning(s)"
fi
echo "$summary"
