#!/bin/bash
set -e
# check input params
if [ $# -lt 1 ]; then
    echo "Usage:"
    echo "  ./build.sh <product_name> [-m|--mode boot_mode] [-v|--version build_version] [-d|--dir build_dir] [-j|--jobs jobs] [--wifi] [--factory]"
    echo ""
    echo "Description:"
    echo "  <product_name> is required, supports srg093x and srg093xw; all other options are optional."
    echo ""
    echo "Options:"
    echo "  -m|--mode       boot mode(either 'normal' or 'secure', 'normal' as the default)"
    echo "  -v|--version    build version"
    echo "  -d|--dir        build dir"
    echo "  -j|--jobs       parallel threads for BB_NUMBER_THREADS and PARALLEL_MAKE (omit to use default)"
    echo "  --wifi          include the internal Wi-Fi/BT, HaLow and cellular layer for all i.MX 93 machines"
    echo "  --factory       include the internal factory layer and AT Server tools"
    echo ""
    echo "Example:"
    echo "  ./build.sh srg093x"
    echo "  ./build.sh srg093x -m secure"
    echo "  ./build.sh srg093x -v SRG093XR01A01_LP6.6.52_2.2.1_V01"
    echo "  ./build.sh srg093xw -v SRG093XWR01A01_LP6.6.52_2.2.1_V01 -d build_srg093xw"
    echo "  ./build.sh srg093x -v SRG093XR01A01_LP6.6.52_2.2.1_V01 -d build_srg093x -j 8"
    echo "  ./build.sh srg093xw --wifi"
    echo "  ./build.sh srg093x --factory"
    echo "  ./build.sh srg093xw --wifi --factory"

    exit 1
fi

# The script lives in <bsp>/sources/meta-quectel-imx93/scripts, so the BSP root
# is two levels above the layer whatever the checkout is called.  Resolve
# symlinks first: the BSP root gets a ./build.sh symlink to this file.
SCRIPT_PATH=$(readlink -f "${BASH_SOURCE[0]}")
SCRIPT_DIR=$(cd "$(dirname "$SCRIPT_PATH")" && pwd)
source "$SCRIPT_DIR/cst-pki.sh"
source "$SCRIPT_DIR/qct-external-dependencies.sh"
LAYER_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
DIR=$(cd "$LAYER_DIR/../.." && pwd)

BUILD_MACHINE=$1
shift

BOOT_MODE="normal"
QUECTEL_MACHINE=
BUILD_DIRECTORY=
BUILD_VERSION=

IS_SECURE=0
JOBS=
FACTORY_MODE=0
WIFI_MODE=0
SECURE_BOOT_LAYER="meta-secure-boot"
QCT_SECURE_BOOT_LAYER="meta-quectel-secure-boot"
NXP_SECURITY_SOURCE="${NXP_SECURITY_SOURCE:-$DIR/sources/meta-nxp-security-reference-design}"
NXP_SECURITY_REV="b9ddc151c452ae09232f5d5cb5c8e52a77617f6e"

if [ -f "$DIR/uuu.exe" ]; then
    UUU_EXE="$DIR/uuu.exe"
else
    UUU_EXE="$DIR/downloads/uuu/uuu.exe"
fi
UUU_NOTICES="$LAYER_DIR/scripts/assets/uuu-licenses"

# The CST bundle follows the same rule: it lives in the layer so that secure
# boot works right after a plain `repo sync`, and a copy in the BSP root still
# takes precedence.
#
# Use explicit/existing PKI first; otherwise generate private local keys.
CST_SRC="$DIR/cst"
[ -x "$CST_SRC/linux64/bin/cst" ] || CST_SRC="$LAYER_DIR/scripts/assets/cst"

CST_KEYS="${CST_KEYS_DIR:-}"
CST_AUTO=0

# A HAB/AHAB signature needs three things in one directory: the CST tool, the
# private keys (keys/), and the PKI output (crts/ holds the certificates plus
# SRK_1_2_3_4_table.bin, which is what csf_ahab.cfg refers to). The layer ships
# the tool only, so when the PKI lives elsewhere cst_signer would resolve
# srktable_file / srk_source against a directory that has no crts/.
#
# CST_KEYS_DIR therefore points at a generated PKI, i.e. the directory that
# ahab_pki_tree.sh produced (it contains keys/ and crts/), and stage_cst merges
# it over the bundle into a throw-away tree used as CST_PATH.
stage_cst() {
    local stage
    if [ -z "$CST_KEYS" ] || ! cst_has_pki "$CST_KEYS"; then
        echo "error, secure boot needs the i.MX AHAB signing PKI, and the layer ships the CST tool only."
        echo "       expected \$CST_KEYS/crts/SRK_1_2_3_4_table.bin"
        echo "              \$CST_KEYS/crts/SRK1_sha256_secp256r1_v3_ca_crt.pem"
        echo "              \$CST_KEYS/keys/SRK1_sha256_secp256r1_v3_ca_key.pem"
        echo "       looked in: ${CST_KEYS:-<unset>}"
        echo "       export CST_KEYS_DIR=/path/to/pki, or place the PKI in $DIR/cst"
        echo "       see README Customer PKI generation for manual generation"
        exit 1
    fi
    if [ "$CST_KEYS" = "$CST_SRC" ]; then
        return 0
    fi
    stage="$DIR/.cst-staged"
    echo "### CST PKI comes from $CST_KEYS, staging a merged CST tree in $stage ###"
    rm -rf "$stage"
    mkdir -p "$stage"
    cp -a "$CST_SRC/." "$stage/" 2>/dev/null
    cp -a "$CST_KEYS/keys/." "$stage/keys/" 2>/dev/null
    cp -a "$CST_KEYS/crts/." "$stage/crts/" 2>/dev/null
    if [ -f "$CST_KEYS/csf_ahab.cfg" ]; then
        cp -a "$CST_KEYS/csf_ahab.cfg" "$stage/"
    fi
    CST_SRC="$stage"
    return 0
}
COMPILE_TIME=$(date +%Y-%m-%d_%H:%M:%S)

while [[ $# -gt 0 ]]; do
    case "$1" in
        -m|--mode)
            BOOT_MODE="$2"
            shift 2
            ;;
        -v|--version)
            BUILD_VERSION="$2"
            shift 2
            ;;
        -d|--dir)
            BUILD_DIRECTORY="$2"
            shift 2
            ;;
        -j|--jobs)
            JOBS="$2"
            shift 2
            ;;
        --factory)
            FACTORY_MODE=1
            shift
            ;;
        --wifi)
            WIFI_MODE=1
            shift
            ;;
        *)
            echo "error: Unknown option $1"
            exit 1
            ;;
    esac
done

case $BOOT_MODE in
    "normal"|"secure")
        ;;
    *)
        echo "error: invalid mode, use 'normal' or 'secure'"
        exit 1
        ;;
esac
# Validate -j value if provided
if [ -n "$JOBS" ]; then
    if ! [[ "$JOBS" =~ ^[0-9]+$ ]] || [ "$JOBS" -lt 1 ]; then
        echo "error: invalid jobs value '$JOBS', must be a positive integer"
        exit 1
    fi
fi
case $BUILD_MACHINE in
    "srg093x"|"SRG093X")
        QUECTEL_MACHINE="imx93-srg093x"
        DEFAULT_BUILD_DIRECTORY="build_srg093x"
        DEFAULT_BUILD_VERSION="SRG093X_TEMP_VERSION_${COMPILE_TIME}"
        ;;
    "srg093xw"|"SRG093XW")
        QUECTEL_MACHINE="imx93-srg093xw"
        DEFAULT_BUILD_DIRECTORY="build_srg093xw"
        DEFAULT_BUILD_VERSION="SRG093XW_TEMP_VERSION_${COMPILE_TIME}"
        ;;
    *)
        echo "error, invalid products, supports srg093x or srg093xw"
        exit
        ;;
esac

qct_fetch_factory_layer() (
    set -e
    local dest="$1" parent tmp
    parent=$(dirname "$dest")
    mkdir -p "$parent"
    tmp=$(mktemp -d "$parent/.qct-factory.XXXXXXXX")
    trap 'rm -rf -- "$tmp"' EXIT

    echo "### Fetching the internal i.MX93 factory layer ###"
    if ! GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=10}" \
        git clone --branch i.MX93-factory --single-branch \
        ssh://gerrit.quecinfo.com:29418/ShortRange/i.MX/meta-quectel-factory "$tmp/source"; then
        echo "error: unable to fetch the internal i.MX93-factory branch." >&2
        return 1
    fi
    if [ ! -f "$tmp/source/conf/layer.conf" ]; then
        echo "error: the internal i.MX93-factory branch does not contain a factory layer." >&2
        return 1
    fi
    mv -T -n -- "$tmp/source" "$dest"
    if [ -e "$tmp/source" ]; then
        echo "error: factory layer destination appeared during download: $dest" >&2
        return 1
    fi
)

if [ "$FACTORY_MODE" -eq 1 ]; then
    FACTORY_LAYER="${QCT_FACTORY_LAYER:-$DIR/sources/meta-quectel-factory}"
    case "$FACTORY_LAYER" in
        /*) ;;
        *) FACTORY_LAYER="$DIR/$FACTORY_LAYER" ;;
    esac
    if [ -z "${QCT_FACTORY_LAYER:-}" ] && [ ! -e "$FACTORY_LAYER" ] && [ ! -L "$FACTORY_LAYER" ]; then
        qct_fetch_factory_layer "$FACTORY_LAYER"
    fi
    if [ ! -f "$FACTORY_LAYER/conf/layer.conf" ]; then
        echo "error: factory layer not found at $FACTORY_LAYER." >&2
        echo "       Set QCT_FACTORY_LAYER to an existing i.MX93 factory layer." >&2
        exit 1
    fi
    FACTORY_LAYER=$(cd "$FACTORY_LAYER" && pwd -P)
    case "$FACTORY_LAYER" in
        *[[:space:]\"\\]*)
            echo "error: factory layer path cannot contain whitespace, quotes or backslashes: $FACTORY_LAYER" >&2
            exit 1
            ;;
    esac
fi

WIFI_LAYER=
if [ "$WIFI_MODE" -eq 1 ]; then
    if [ -n "${QCT_WIFI_LAYER:-}" ]; then
        WIFI_LAYER="$QCT_WIFI_LAYER"
    elif [ "$FACTORY_MODE" -eq 1 ]; then
        WIFI_LAYER="$FACTORY_LAYER/meta-quectel-wifi"
    else
        FACTORY_ROOT="${QCT_FACTORY_LAYER:-$DIR/sources/meta-quectel-factory}"
        case "$FACTORY_ROOT" in
            /*) ;;
            *) FACTORY_ROOT="$DIR/$FACTORY_ROOT" ;;
        esac
        if [ -f "$FACTORY_ROOT/meta-quectel-wifi/conf/layer.conf" ]; then
            WIFI_LAYER="$FACTORY_ROOT/meta-quectel-wifi"
        elif [ -f "$DIR/sources/meta-quectel-wifi/conf/layer.conf" ]; then
            WIFI_LAYER="$DIR/sources/meta-quectel-wifi"
        else
            if [ -z "${QCT_FACTORY_LAYER:-}" ] && [ ! -e "$FACTORY_ROOT" ] && [ ! -L "$FACTORY_ROOT" ]; then
                qct_fetch_factory_layer "$FACTORY_ROOT"
            fi
            WIFI_LAYER="$FACTORY_ROOT/meta-quectel-wifi"
        fi
    fi
    case "$WIFI_LAYER" in
        /*) ;;
        *) WIFI_LAYER="$DIR/$WIFI_LAYER" ;;
    esac
    if [ ! -f "$WIFI_LAYER/conf/layer.conf" ]; then
        echo "error: Wi-Fi layer not found at $WIFI_LAYER." >&2
        echo "       Set QCT_WIFI_LAYER to an existing meta-quectel-wifi layer." >&2
        echo "       Or set QCT_FACTORY_LAYER to the factory checkout containing meta-quectel-wifi." >&2
        exit 1
    fi
    WIFI_LAYER=$(cd "$WIFI_LAYER" && pwd -P)
    case "$WIFI_LAYER" in
        *[[:space:]\"\\]*)
            echo "error: Wi-Fi layer path cannot contain whitespace, quotes or backslashes: $WIFI_LAYER" >&2
            exit 1
            ;;
    esac
fi

MACHINE_SETUP_SCRIPT="$LAYER_DIR/scripts/qct-setup-release.sh"
QUECTEL_VERSION_FILE="$LAYER_DIR/recipes-quectel-app/quectel-version/files/quectel_project_version"

[ -z "$BUILD_DIRECTORY" ] && BUILD_DIRECTORY=$DEFAULT_BUILD_DIRECTORY
[ -z "$BUILD_VERSION" ] && BUILD_VERSION=$DEFAULT_BUILD_VERSION
QCT_BUILD_CONF="$DIR/$BUILD_DIRECTORY/conf/local.conf"

qct_require_bsp_license "$QCT_BUILD_CONF" "$DIR/sources/meta-imx/LICENSE.txt"
qct_require_ap1302_license "$QCT_BUILD_CONF"
qct_require_uuu_license "$QCT_BUILD_CONF" "$UUU_EXE" "$DIR/uuu-licenses" "$UUU_NOTICES"
if [ "$BOOT_MODE" = "secure" ]; then
    qct_require_security_license "$QCT_BUILD_CONF"
fi

if [ ! -f "$UUU_EXE" ]; then
    qct_fetch_uuu "$UUU_EXE"
fi
if [ "$BOOT_MODE" = "secure" ] && [ ! -e "$NXP_SECURITY_SOURCE" ] && [ ! -L "$NXP_SECURITY_SOURCE" ]; then
    qct_fetch_security_layer "$NXP_SECURITY_SOURCE"
fi

echo $BUILD_VERSION > $QUECTEL_VERSION_FILE

cd "$DIR"

if [ "$WIFI_MODE" -eq 1 ]; then
    SRG_PROJECT_NAME="${BUILD_MACHINE,,}"
    SRG_PROJECT_NAME="${SRG_PROJECT_NAME%w}"
    QCT_BSP_ROOT="$DIR" SRG_PROJECT_NAME="$SRG_PROJECT_NAME" \
        bash "$WIFI_LAYER/scripts/check-wifi-firmware.sh"
fi

# Fail before the multi-hour bitbake run, not after it, when an input that is
# only needed for packaging is missing.
if [ ! -f "$UUU_EXE" ]; then
    echo "error: uuu.exe not found (looked in $DIR and $DIR/downloads/uuu)" >&2
    exit 1
fi
if ! echo "a3c7241650c05dd6373a6aef086b34322c013103da729c1b446ec86694309939  $UUU_EXE" | sha256sum --check --status; then
    if [ "$UUU_EXE" = "$DIR/uuu.exe" ] && [ -s "$DIR/uuu-licenses/LICENSE" ]; then
        UUU_NOTICES="$DIR/uuu-licenses"
    else
        echo "error: UUU checksum mismatch; a custom $DIR/uuu.exe requires $DIR/uuu-licenses/LICENSE and applicable notices" >&2
        exit 1
    fi
fi
if [ ! -s "$UUU_NOTICES/LICENSE" ]; then
    echo "error: UUU license and third-party notices missing from $UUU_NOTICES" >&2
    exit 1
fi
if [ "$UUU_NOTICES" = "$LAYER_DIR/scripts/assets/uuu-licenses" ]; then
    for notice in README.md SCR-mfgtools.txt SBOM.spdx.json libusb-COPYING \
        zlib-README zstd-LICENSE bzip2-LICENSE tinyxml2-LICENSE.txt Apache-2.0.txt; do
        if [ ! -s "$UUU_NOTICES/$notice" ]; then
            echo "error: UUU notice is missing: $UUU_NOTICES/$notice" >&2
            exit 1
        fi
    done
fi
if [ "$BOOT_MODE" = "secure" ] && [ ! -x "$CST_SRC/linux64/bin/cst" ]; then
    echo "error, secure boot needs the NXP CST package (looked in $DIR/cst and $LAYER_DIR/scripts/assets/cst)"
    exit 1
fi
if [ "$BOOT_MODE" = "secure" ]; then
    if [ ! -f "$NXP_SECURITY_SOURCE/$SECURE_BOOT_LAYER/conf/layer.conf" ] ||
       ! git -C "$NXP_SECURITY_SOURCE" rev-parse --show-toplevel >/dev/null 2>&1 ||
       [ "$(git -C "$NXP_SECURITY_SOURCE" rev-parse HEAD)" != "$NXP_SECURITY_REV" ]; then
        echo "error: NXP secure boot checkout is missing or not at $NXP_SECURITY_REV: $NXP_SECURITY_SOURCE" >&2
        echo "       Supply a clean checkout at the required commit or remove the incorrect checkout." >&2
        exit 1
    fi
    if ! NXP_SECURITY_STATUS=$(git -C "$NXP_SECURITY_SOURCE" status --porcelain --untracked-files=normal); then
        echo "error: cannot inspect NXP secure boot checkout: $NXP_SECURITY_SOURCE" >&2
        exit 1
    fi
    if [ -n "$NXP_SECURITY_STATUS" ]; then
        echo "error: NXP secure boot checkout has local changes: $NXP_SECURITY_SOURCE" >&2
        exit 1
    fi
    if [ -z "$CST_KEYS" ]; then
        if cst_has_private_keys "$DIR/cst"; then
            CST_KEYS="$DIR/cst"
        elif cst_has_private_keys "$LAYER_DIR/scripts/assets/cst"; then
            CST_KEYS="$LAYER_DIR/scripts/assets/cst"
        else
            CST_KEYS=$(generate_cst_pki "$LAYER_DIR/scripts/assets/cst" \
                "$DIR/.cst-generated/$QUECTEL_MACHINE")
            CST_SRC="$CST_KEYS"
            CST_AUTO=1
        fi
    fi
    stage_cst
    echo "### Using signing PKI: $CST_KEYS ###"
fi



ensure_commercial_license() {
    local conf="$1"
    if [ ! -f "$conf" ]; then
        return 0
    fi
    if grep -qE '^[[:space:]]*LICENSE_FLAGS_ACCEPTED[^#]*(=|:=|\+=|=\+|\.=|\?=|:append|:prepend).*commercial' "$conf"; then
        return 0
    fi
    {
        printf '\n# Accept commercial licenses (for gstreamer1.0-libav, etc.)\n'
        printf '%s\n' 'LICENSE_FLAGS_ACCEPTED += "commercial"'
    } >> "$conf"
    echo "### Added commercial license acceptance to $conf ###"
}

ensure_quectel_layers() {
    local show_layers spec layer_name layer_path configured
    if ! show_layers=$(bitbake-layers show-layers); then
        echo "error: unable to inspect configured BitBake layers." >&2
        exit 1
    fi
    for spec in \
        "quectel-imx93:$LAYER_DIR" \
        "swupdate:$LAYER_DIR/layers/meta-swupdate" \
        "swupdate-imx:$LAYER_DIR/layers/meta-swupdate-imx"; do
        layer_name=${spec%%:*}
        layer_path=${spec#*:}
        if [ ! -d "$layer_path" ]; then
            continue
        fi
        configured=$(printf '%s\n' "$show_layers" | awk -v n="$layer_name" '$1 == n { print $2 }')
        if [ -n "$configured" ]; then
            if [ ! -d "$configured" ] || [ "$(cd "$configured" && pwd -P)" != "$(cd "$layer_path" && pwd -P)" ]; then
                echo "error: a different $layer_name layer is already configured: $configured" >&2
                exit 1
            fi
        else
            echo "### Adding required Quectel layer: $layer_name ($layer_path) ###"
            bitbake-layers add-layer "$layer_path"
            if ! show_layers=$(bitbake-layers show-layers); then
                echo "error: unable to inspect configured BitBake layers after adding $layer_name." >&2
                exit 1
            fi
        fi
    done
}

secure_build_env() {
    if [ -d $DIR/$BUILD_DIRECTORY/tmp/deploy/images/$QUECTEL_MACHINE/ ]; then
        files=( $(find "$DIR/$BUILD_DIRECTORY/tmp/deploy/images/$QUECTEL_MACHINE/" -name "signed-*.bin-flash_singleboot") )
        if [ ${#files[@]} -gt 0 ]; then
            IS_SECURE=1
        else
            IS_SECURE=0
        fi
    fi
}

# Removing a Yocto build directory deletes hundreds of thousands of files under
# tmp/ and prints nothing while it does, which is indistinguishable from a hang.
# Emit a heartbeat so the wait is visibly progressing.
clean_build_dir() {
    local target="$1"
    local elapsed=0

    echo "### Removing $target, this deletes tmp/ and can take several minutes ###"
    ( while :; do
          sleep 15
          elapsed=$((elapsed + 15))
          echo "###   ...still removing (${elapsed}s elapsed)"
      done ) &
    local heartbeat=$!

    rm -rf "$target"

    kill "$heartbeat" 2>/dev/null
    wait "$heartbeat" 2>/dev/null || true
    echo "### Build directory removed, recreating the build environment ###"
}

### If switching the build between the two boot modes, the build environment must be completely cleaned.
### TODO: You can consider removing only the affected components, such as imx-boot.

if [ -d "$BUILD_DIRECTORY" ]; then

    secure_build_env
    if [ "$BOOT_MODE" = "secure" ] && [ $IS_SECURE -ne 1 ]; then
        echo "### Switching the build environment form 'normal boot' to 'secure boot', please wait... ###"
        clean_build_dir "$BUILD_DIRECTORY"
        EULA="$EULA" MACHINE=$QUECTEL_MACHINE DISTRO=fsl-imx-xwayland source $MACHINE_SETUP_SCRIPT -b $BUILD_DIRECTORY
    elif [ "$BOOT_MODE" = "normal" ] && [ $IS_SECURE -eq 1 ]; then
        echo "### Switching the build environment form 'secure boot' to 'normal boot', please wait... ###"
        clean_build_dir "$BUILD_DIRECTORY"
        EULA="$EULA" MACHINE=$QUECTEL_MACHINE DISTRO=fsl-imx-xwayland source $MACHINE_SETUP_SCRIPT -b $BUILD_DIRECTORY
    else
        source setup-environment $BUILD_DIRECTORY
    fi
else
    EULA="$EULA" MACHINE=$QUECTEL_MACHINE DISTRO=fsl-imx-xwayland source $MACHINE_SETUP_SCRIPT -b $BUILD_DIRECTORY
fi
ensure_quectel_layers
ensure_commercial_license "$QCT_BUILD_CONF"
qct_record_licenses "$QCT_BUILD_CONF"
if grep -Fq "$LAYER_DIR/layers/meta-nxp-security-reference-design/" "$DIR/$BUILD_DIRECTORY/conf/bblayers.conf"; then
    echo "error: build directory references the old bundled secure boot layer." >&2
    echo "       Use a new build directory or remove the old layer entry from conf/bblayers.conf." >&2
    exit 1
fi
### Use different bblayers configuration files for secure boot mode and normal boot mode.
if [ "$BOOT_MODE" = "secure" ]; then
    if ! bitbake-layers show-layers | grep -q "$SECURE_BOOT_LAYER"; then
        bitbake-layers add-layer "$NXP_SECURITY_SOURCE/$SECURE_BOOT_LAYER"
    fi
    if ! bitbake-layers show-layers | grep -q "$QCT_SECURE_BOOT_LAYER"; then
        bitbake-layers add-layer "$LAYER_DIR/layers/$QCT_SECURE_BOOT_LAYER"
    fi
    # `?=` is first-wins in bitbake, so a stale CST_PATH from an earlier run
    # would silently keep pointing at the old tree. Rewrite the line instead of
    # appending a second one.
    if grep -q '^CST_PATH' "$DIR/$BUILD_DIRECTORY/conf/local.conf"; then
        sed -i "s|^CST_PATH .*|CST_PATH ?= '$CST_SRC'|" "$DIR/$BUILD_DIRECTORY/conf/local.conf"
    else
        echo "CST_PATH ?= '$CST_SRC'" >> "$DIR/$BUILD_DIRECTORY/conf/local.conf"
    fi
else
    if bitbake-layers show-layers | grep -q "$QCT_SECURE_BOOT_LAYER"; then
        bitbake-layers remove-layer "$QCT_SECURE_BOOT_LAYER"
    fi
    if bitbake-layers show-layers | grep -q "$SECURE_BOOT_LAYER"; then
        bitbake-layers remove-layer "$SECURE_BOOT_LAYER"
    fi
fi
### Set parallel build threads if -j is provided
LOCAL_CONF="$DIR/$BUILD_DIRECTORY/conf/local.conf"
if [ -n "$JOBS" ]; then
    # Replace existing BB_NUMBER_THREADS or append
    if grep -qE '^BB_NUMBER_THREADS' "$LOCAL_CONF"; then
        sed -i "s/^BB_NUMBER_THREADS.*/BB_NUMBER_THREADS = \"$JOBS\"/" "$LOCAL_CONF"
    else
        echo "BB_NUMBER_THREADS = \"$JOBS\"" >> "$LOCAL_CONF"
    fi
    # Replace existing PARALLEL_MAKE or append
    if grep -qE '^PARALLEL_MAKE' "$LOCAL_CONF"; then
        sed -i "s/^PARALLEL_MAKE.*/PARALLEL_MAKE = \"-j $JOBS\"/" "$LOCAL_CONF"
    else
        echo "PARALLEL_MAKE = \"-j $JOBS\"" >> "$LOCAL_CONF"
    fi
    echo "#################### Parallel build: BB_NUMBER_THREADS=$JOBS, PARALLEL_MAKE=\"-j $JOBS\" (written to local.conf) ##########################"
else
    echo "#################### Parallel build: using default threads from local.conf ##########################"
fi

IMAGE_TARGET=qct-image-base
if [ "$BOOT_MODE" = "secure" ]; then
    IMAGE_TARGET=qct-image-base-secure-boot
fi
if [ "$FACTORY_MODE" -eq 1 ]; then
    IMAGE_TARGET=qct-image-factory
    if [ "$BOOT_MODE" = "secure" ]; then
        IMAGE_TARGET=qct-image-factory-secure-boot
    fi
fi

EXTRA_PRECONF=
if [ "$FACTORY_MODE" -eq 1 ] || [ "$WIFI_MODE" -eq 1 ]; then
    if ! CONFIGURED_LAYERS=$(bitbake-layers show-layers); then
        echo "error: unable to inspect configured BitBake layers." >&2
        exit 1
    fi
    EXTRA_LAYERS=
    if [ "$FACTORY_MODE" -eq 1 ]; then
        CONFIGURED_FACTORY=$(printf '%s\n' "$CONFIGURED_LAYERS" | awk '$1 == "quectel-factory" { print $2 }')
        if [ -n "$CONFIGURED_FACTORY" ]; then
            CONFIGURED_FACTORY=$(cd "$CONFIGURED_FACTORY" && pwd -P)
            if [ "$CONFIGURED_FACTORY" != "$FACTORY_LAYER" ]; then
                echo "error: a different factory layer is already configured: $CONFIGURED_FACTORY" >&2
                exit 1
            fi
        else
            EXTRA_LAYERS="${EXTRA_LAYERS:+$EXTRA_LAYERS }$FACTORY_LAYER"
        fi
    fi
    if [ "$WIFI_MODE" -eq 1 ]; then
        CONFIGURED_WIFI=$(printf '%s\n' "$CONFIGURED_LAYERS" | awk '$1 == "quectel-wifi" { print $2 }')
        if [ -n "$CONFIGURED_WIFI" ]; then
            CONFIGURED_WIFI=$(cd "$CONFIGURED_WIFI" && pwd -P)
            if [ "$CONFIGURED_WIFI" != "$WIFI_LAYER" ]; then
                echo "error: a different Wi-Fi layer is already configured: $CONFIGURED_WIFI" >&2
                exit 1
            fi
        else
            EXTRA_LAYERS="${EXTRA_LAYERS:+$EXTRA_LAYERS }$WIFI_LAYER"
        fi
    fi
    if [ -n "$EXTRA_LAYERS" ]; then
        EXTRA_PRECONF=$(mktemp --suffix=.conf "${TMPDIR:-/tmp}/qct-extra-layers.XXXXXXXX")
        trap 'rm -f -- "$EXTRA_PRECONF"' EXIT
        printf 'BBLAYERS:append = " %s"\n' "$EXTRA_LAYERS" > "$EXTRA_PRECONF"
    fi
fi

rm -rf $DIR/images/$QUECTEL_MACHINE
if [ "$BOOT_MODE" = "secure" ]; then
    echo "#################### Create secure-boot WIC image ##########################"
    if [ "$CST_AUTO" -eq 1 ]; then
        bitbake imx-boot-signature linux-imx-signature -c compile -f
        bitbake imx-boot-signature linux-imx-signature -c deploy -f
    fi
fi
if [ -n "$EXTRA_PRECONF" ]; then
    bitbake -r "$EXTRA_PRECONF" "$IMAGE_TARGET"
    bitbake -r "$EXTRA_PRECONF" swupdate-image
else
    bitbake "$IMAGE_TARGET"
    bitbake swupdate-image
fi
echo "#################### Compilation done, packaging image... ##########################"

mkdir -p $DIR/images
cd $DIR/images
rm $QUECTEL_MACHINE -rvf; mkdir $QUECTEL_MACHINE
cd $QUECTEL_MACHINE
install -m 755 "$UUU_EXE" ./uuu.exe
cp -a "$UUU_NOTICES" ./uuu-licenses
if [ "$BOOT_MODE" = "secure" ]; then
    cp $DIR/$BUILD_DIRECTORY/tmp/deploy/images/$QUECTEL_MACHINE/signed-*.bin-flash_singleboot .
else
    cp $DIR/$BUILD_DIRECTORY/tmp/deploy/images/$QUECTEL_MACHINE/*.bin-flash_singleboot .
fi
cp "$DIR/$BUILD_DIRECTORY/tmp/deploy/images/$QUECTEL_MACHINE/${IMAGE_TARGET}-${QUECTEL_MACHINE}.rootfs.wic.zst" .
zstd -d *.wic.zst

boot_files=(*.bin-flash_singleboot)
if [ ${#boot_files[@]} -eq 0 ]; then
    echo "error, can't find *.bin-flash_singleboot"
    exit 1
fi

wic_files=(*.wic)
if [ ${#wic_files[@]} -eq 0 ]; then
    echo "error, can't find *.wic"
    exit 1
fi

boot_file="${boot_files[0]}"
wic_file="${wic_files[0]}"

echo "boot_file:$boot_file"
echo "wic_file:$wic_file"

cat > uuu.auto << EOF
uuu_version 1.5.233

# This command will be run when i.MX6/7 i.MX8MM, i.MX8MQ
SDP: boot -f $boot_file

# This command will be run when ROM support stream mode
# i.MX8QXP, i.MX8QM
SDPS: boot -f $boot_file

# These commands will be run when use SPL and will be skipped if no spl
# SDPU will be deprecated. please use SDPV instead of SDPU
# {
SDPU: delay 1000
SDPU: write -f $boot_file -offset 0x57c00
SDPU: jump
# }

# These commands will be run when use SPL and will be skipped if no spl
# if (SPL support SDPV)
# {
SDPV: delay 1000
SDPV: write -f $boot_file -skipspl
SDPV: jump
# }

FB: ucmd setenv fastboot_dev mmc
FB: ucmd setenv mmcdev \${emmc_dev}
FB: ucmd mmc dev \${emmc_dev}
FB: flash -raw2sparse all  $wic_file
FB: flash bootloader $boot_file
FB: ucmd if env exists emmc_ack; then ; else setenv emmc_ack 0; fi;
FB: ucmd mmc partconf \${emmc_dev} \${emmc_ack} 1 0
FB: done
EOF

printf '%s\n' "$BUILD_VERSION" > version.txt

echo "#################### Packing image done, location:images/${QUECTEL_MACHINE} ##########################"
echo "#################### Using \"uuu.exe uuu.auto\" to download image to board ##########################"
