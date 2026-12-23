#!/bin/sh
#
# Quectel SRG093X (i.MX 93) Yocto Project Build Environment Setup Script
#
# Copyright 2026 Quectel
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin St, Fifth Floor, Boston, MA  02110-1301  USA


echo "MACHINE = $MACHINE"

# Remember the BSP root: imx-setup-release.sh chdir()s into the build directory,
# so relative paths below would otherwise resolve against the build dir.
QCT_BSP_DIR=$(pwd)

# Directory holding this script (only meaningful when it is sourced from bash).
if [ -n "${BASH_SOURCE:-}" ]; then
    QCT_SCRIPT_DIR=$(cd "$(dirname "$BASH_SOURCE")" 2>/dev/null && pwd)
fi

# Accept both the new (meta-quectel-imx93) and the legacy (meta-quectel) layer
# directory name, so a tree that has not been renamed yet still builds.
QCT_LAYER_DIR=""
for cand in "${QCT_BSP_DIR}/sources/meta-quectel-imx93" "${QCT_BSP_DIR}/sources/meta-quectel"; do
    if [ -d "$cand" ]; then
        QCT_LAYER_DIR="$cand"
        break
    fi
done
QCT_SCRIPTS="${QCT_SCRIPT_DIR:-${QCT_LAYER_DIR}/scripts}"

if [ ! -f "$QCT_SCRIPTS/qct-external-dependencies.sh" ]; then
    echo "error: license helper not found in $QCT_SCRIPTS" >&2
    return 1 2>/dev/null || exit 1
fi
. "$QCT_SCRIPTS/qct-external-dependencies.sh"
QCT_REQUESTED_BUILD=build
QCT_EXPECT_BUILD=0
for QCT_ARG in "$@"; do
    if [ "$QCT_EXPECT_BUILD" = 1 ]; then
        QCT_REQUESTED_BUILD=$QCT_ARG
        QCT_EXPECT_BUILD=0
        continue
    fi
    case "$QCT_ARG" in
        -b) QCT_EXPECT_BUILD=1 ;;
        -b?*) QCT_REQUESTED_BUILD=${QCT_ARG#-b} ;;
    esac
done
case "$QCT_REQUESTED_BUILD" in
    /*) QCT_REQUESTED_CONF="$QCT_REQUESTED_BUILD/conf/local.conf" ;;
    *) QCT_REQUESTED_CONF="$QCT_BSP_DIR/$QCT_REQUESTED_BUILD/conf/local.conf" ;;
esac
if ! qct_require_bsp_license "$QCT_REQUESTED_CONF" "$QCT_BSP_DIR/sources/meta-imx/LICENSE.txt" ||
   ! qct_require_ap1302_license "$QCT_REQUESTED_CONF"; then
    return 1 2>/dev/null || exit 1
fi

# Shared cache ($IMX93_SHARED_CACHE, /home/share/imx93-cache by default):
#
#   <cache>/downloads : read-only baseline, symlinked into the BSP's downloads/
#   <cache>/git2      : read-only bare repositories, each cloned into
#                       downloads/git2 as a private mirror that borrows its
#                       objects through Git alternates
#   <cache>/sstate    : read-only sstate mirror
#
# It is used only when downloads/, git2/ and sstate/ can all be read. Otherwise
# nothing cache-related is written to local.conf: hosts without the share
# (customers, containers) build with the stock BitBake defaults and fetch from
# PREMIRRORS first and upstream second.
QCT_SHARED_CACHE=${IMX93_SHARED_CACHE:-/home/share/imx93-cache}
QCT_SHARED_REASON=
if [ ! -d "$QCT_SHARED_CACHE" ]; then
    QCT_SHARED_REASON="not found"
elif [ ! -r "$QCT_SHARED_CACHE" ] || [ ! -x "$QCT_SHARED_CACHE" ]; then
    QCT_SHARED_REASON="not readable"
elif [ -z "$(ls -A "$QCT_SHARED_CACHE" 2>/dev/null)" ]; then
    QCT_SHARED_REASON="empty"
else
    for QCT_CACHE_DIR in downloads git2 sstate; do
        if [ ! -d "$QCT_SHARED_CACHE/$QCT_CACHE_DIR" ] ||
            [ ! -r "$QCT_SHARED_CACHE/$QCT_CACHE_DIR" ] ||
            [ ! -x "$QCT_SHARED_CACHE/$QCT_CACHE_DIR" ]; then
            QCT_SHARED_REASON="incomplete or unreadable ($QCT_CACHE_DIR/)"
            break
        fi
    done
    unset QCT_CACHE_DIR
fi
if [ -z "$QCT_SHARED_REASON" ]; then
    echo "Shared cache: $QCT_SHARED_CACHE"
else
    echo "Shared cache $QCT_SHARED_CACHE: $QCT_SHARED_REASON; using BitBake defaults"
fi

if ! EULA=$EULA DISTRO=$DISTRO MACHINE=$MACHINE . ./imx-setup-release.sh "$@"; then
    echo "error: i.MX build environment setup failed" >&2
    return 1 2>/dev/null || exit 1
fi
# imx-setup-release.sh does not know about this layer; add it once.
if [ -n "$QCT_LAYER_DIR" ] && ! grep -q "meta-quectel" conf/bblayers.conf; then
    echo "# layers for i.MX Quectel SRG093X" >> conf/bblayers.conf
    echo "BBLAYERS += \"$QCT_LAYER_DIR\"" >> conf/bblayers.conf
fi

# qct-image-base installs swupdate, and swupdate-image is built on top of it.
# Both layers are bundled inside this repository under layers/, so a plain
# repo sync is enough to build.
for extra in meta-swupdate meta-swupdate-imx; do
    if [ -n "$QCT_LAYER_DIR" ] && [ -d "$QCT_LAYER_DIR/layers/$extra" ] \
        && ! grep -q "$extra" conf/bblayers.conf; then
        echo "BBLAYERS += \"$QCT_LAYER_DIR/layers/$extra\"" >> conf/bblayers.conf
    fi
done

if ! grep -q "LICENSE_FLAGS_ACCEPTED" conf/local.conf; then
    echo "# Accept commercial licenses (for gstreamer1.0-libav, etc.)" >> conf/local.conf
    echo "LICENSE_FLAGS_ACCEPTED += \"commercial\"" >> conf/local.conf
fi
if ! qct_record_licenses conf/local.conf; then
    echo "error: could not record accepted licenses in conf/local.conf" >&2
    return 1 2>/dev/null || exit 1
fi

# Guarded: re-running the setup script must not append a second copy, otherwise
# PREMIRRORS grows on every run and bitbake reparses the changed metadata.
if ! grep -q "^QUECTEL_MIRROR" conf/local.conf; then
cat >> "conf/local.conf" << 'EOF'

# Internal mirror
QUECTEL_MIRROR = "ftp://mirrors.quectel.com/src_files/short-range/srg09x"

PREMIRRORS:prepend = " \
    http://.*/.* ${QUECTEL_MIRROR}/ \n \
    https://.*/.* ${QUECTEL_MIRROR}/ \n \
    svn://.*/.* ${QUECTEL_MIRROR}/ \n \
    git://.*/.* ${QUECTEL_MIRROR}/ \n \
    gitsm://.*/.* ${QUECTEL_MIRROR}/ \n \
    ftp://.*/.* ${QUECTEL_MIRROR}/ \n \
"

BB_ALLOW_TOP_LEVEL_GIT = "1"

EOF
fi

# The cache settings live in a managed block of conf/local.conf that is
# regenerated in place on every run, so sourcing again follows the share when
# it appears or disappears. Without the share the block is removed entirely.
# The block written by older versions is replaced, and so is the
# BB_FETCH_PREMIRRORONLY = "1" they added after BB_ALLOW_TOP_LEVEL_GIT: files
# missing from QUECTEL_MIRROR must still be fetched from upstream.
QCT_CACHE_BEGIN="# >>> IMX93 shared cache (managed by qct-setup-release.sh) >>>"
QCT_CACHE_END="# <<< IMX93 shared cache <<<"
QCT_CACHE_BLOCK=$(mktemp "${TMPDIR:-/tmp}/qct-cache-block.XXXXXX") || return 1 2>/dev/null || exit 1
QCT_CACHE_CONF=$(mktemp "${TMPDIR:-/tmp}/qct-local-conf.XXXXXX") || {
    rm -f "$QCT_CACHE_BLOCK"
    return 1 2>/dev/null || exit 1
}
if [ -z "$QCT_SHARED_REASON" ]; then
    cat > "$QCT_CACHE_BLOCK" << EOF
$QCT_CACHE_BEGIN
IMX93_SHARED_CACHE = "$QCT_SHARED_CACHE"
# Private bare clones seeded by scripts/imx93-cache-seed.sh. They belong to
# this user, so Git's ownership check passes and BitBake can fetch into them,
# while their objects are borrowed from \${IMX93_SHARED_CACHE}/git2.
GITDIR = "\${DL_DIR}/git2"
# sstate stays with the build directory: hits are unpacked from the mirror.
SSTATE_DIR = "\${TOPDIR}/sstate-cache"
SSTATE_MIRRORS ?= "file://.* file://\${IMX93_SHARED_CACHE}/sstate/PATH"
# BB_SIGNATURE_HANDLER and BB_HASHSERVE stay at poky's default (OEEquivHash),
# which the baseline was built with. The thread counts end up in task
# signatures; pin them so the baseline matches on any number of cores.
XZ_THREADS = "8"
ZSTD_THREADS = "8"
$QCT_CACHE_END
EOF
fi

# setup-environment strips comments when it regenerates local.conf from a
# copied one, so a block may also start at its first assignment.
awk -v begin="$QCT_CACHE_BEGIN" -v end="$QCT_CACHE_END" \
    -v legacy_head='# ---- IMX93_SHARED_CACHE: frozen baseline cache + local writable caches ----' \
    -v legacy_vars='IMX93_SHARED_CACHE ?=|IMX93_SHARED_CACHE = "' \
    -v legacy_end='ZSTD_THREADS = "8"' \
    -v legacy_tail='# BB_SIGNATURE_HANDLER and BB_HASHSERVE are deliberately NOT overridden. The|# baseline is built with poky'"'"'s default (OEEquivHash plus a local hash server);|# switching to basichash changes every task signature and drops the mirror hit|# rate to roughly zero.' \
    -v anchor='BB_ALLOW_TOP_LEVEL_GIT = "1"' -v drop='BB_FETCH_PREMIRRORONLY = "1"' \
    -v blockfile="$QCT_CACHE_BLOCK" '
function push(line) { out[++m] = line }
function emit(blank,  line) {
    if (done) return
    done = 1
    if (!has_block) return
    if (blank) push("")
    while ((getline line < blockfile) > 0) push(line)
    close(blockfile)
}
function starts_block(line,  i) {
    if (line == begin || line == legacy_head) return 1
    for (i = 1; i <= nvars; i++)
        if (index(line, vars[i]) == 1) return 1
    return 0
}
BEGIN {
    has_block = (getline probe < blockfile) > 0
    close(blockfile)
    nvars = split(legacy_vars, vars, "|")
    ntail = (legacy_tail == "") ? 0 : split(legacy_tail, tails, "|")
}
skip != "" {
    buf[++n] = $0
    if ($0 == skip) {
        skip = ""
        n = 0
        emit(blank_before)
        tail = (ntail > 0) ? 1 : 0
        held = 0
    }
    next
}
tail {
    if ($0 == "") { held++; next }
    if ($0 == tails[tail]) {
        held = 0
        tail = (tail < ntail) ? tail + 1 : 0
        next
    }
    while (held > 0) { push(""); held-- }
    tail = 0
}
starts_block($0) {
    blank_before = (m > 0 && out[m] == "")
    if (blank_before) m--
    skip = ($0 == begin) ? end : legacy_end
    n = 0
    buf[++n] = $0
    after_anchor = 0
    next
}
$0 == anchor { after_anchor = 1; push($0); next }
after_anchor && $0 == drop {
    if (out[m] == "") m--
    after_anchor = 0
    next
}
$0 != "" { after_anchor = 0 }
{ push($0) }
END {
    while (held > 0) { push(""); held-- }
    # An unterminated block is kept as it was rather than dropped.
    if (skip != "") {
        if (blank_before) push("")
        for (i = 1; i <= n; i++) push(buf[i])
    }
    if (!done && has_block) {
        if (m > 0 && out[m] != "") push("")
        emit(0)
    }
    for (i = 1; i <= m; i++) print out[i]
}' conf/local.conf > "$QCT_CACHE_CONF" || {
    rm -f "$QCT_CACHE_BLOCK" "$QCT_CACHE_CONF"
    echo "error: failed to update conf/local.conf" >&2
    return 1 2>/dev/null || exit 1
}
# Rewrite only on change: an unchanged local.conf does not trigger a reparse.
if ! cmp -s "$QCT_CACHE_CONF" conf/local.conf; then
    cat "$QCT_CACHE_CONF" > conf/local.conf
fi
rm -f "$QCT_CACHE_BLOCK" "$QCT_CACHE_CONF"

# Seed private mirrors and download links from the share, or drop the ones
# that depended on it once it is gone. Neither step can fail the setup:
# BitBake fetches whatever is not in DL_DIR.
if [ ! -f "$QCT_SCRIPTS/imx93-cache-seed.sh" ]; then
    echo "warning: $QCT_SCRIPTS/imx93-cache-seed.sh not found, DL_DIR is not seeded" >&2
elif [ -z "$QCT_SHARED_REASON" ]; then
    bash "$QCT_SCRIPTS/imx93-cache-seed.sh" "$QCT_SHARED_CACHE" "$QCT_BSP_DIR/downloads" ||
        echo "warning: seeding from $QCT_SHARED_CACHE failed; BitBake fetches what is missing" >&2
elif [ -d "$QCT_BSP_DIR/downloads" ]; then
    bash "$QCT_SCRIPTS/imx93-cache-seed.sh" --release "$QCT_SHARED_CACHE" "$QCT_BSP_DIR/downloads"
fi
unset QCT_SHARED_CACHE QCT_SHARED_REASON QCT_CACHE_BEGIN QCT_CACHE_END \
    QCT_CACHE_BLOCK QCT_CACHE_CONF

# Convenience entry point: expose ./build.sh in the BSP root so the next build
# is a single command instead of hunting for the script under sources/.
if [ -n "$QCT_LAYER_DIR" ] && [ -x "$QCT_LAYER_DIR/scripts/build.sh" ]; then
    QCT_BUILD_LINK="$QCT_BSP_DIR/build.sh"
    if [ ! -e "$QCT_BUILD_LINK" ] || [ -L "$QCT_BUILD_LINK" ]; then
        ln -sfn "$QCT_LAYER_DIR/scripts/build.sh" "$QCT_BUILD_LINK"
    fi
fi

echo ""
echo "Quectel SRG093X setup complete and it can generate Yocto images now."
