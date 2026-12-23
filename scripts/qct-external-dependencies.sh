#!/bin/sh

qct_show_license() (
    local kind="$1" source="$2" tmp license
    if ! command -v less >/dev/null 2>&1; then
        printf 'error: install less to review the license interactively.\n' >&2
        return 1
    fi
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/qct-license.XXXXXXXX") || return 1
    trap 'rm -rf -- "$tmp"' EXIT HUP INT TERM
    license="$tmp/license.txt"
    case "$kind" in
        file)
            license="$source"
            ;;
        pdf|url)
            if [ "$kind" = pdf ] && ! command -v pdftotext >/dev/null 2>&1; then
                printf 'error: install poppler-utils (pdftotext) to review the AP1302 license.\n' >&2
                return 1
            fi
            printf 'Downloading license for review: %s\n' "$source" >&2
            if ! curl --fail --location --retry 2 "$source" -o "$tmp/download"; then
                printf 'error: could not download the license for review.\n' >&2
                return 1
            fi
            if [ "$kind" = pdf ]; then
                if ! pdftotext -layout "$tmp/download" "$license"; then
                    printf 'error: could not extract the PDF license text.\n' >&2
                    return 1
                fi
            else
                mv "$tmp/download" "$license" || return 1
            fi
            ;;
        directory)
            if ! find -L "$source" -type f -exec sh -c '
                for file do
                    printf "\n========== %s ==========\n\n" "$file" || exit 1
                    case "$file" in
                        *.pdf|*.PDF) pdftotext -layout "$file" - || exit 1 ;;
                        *) cat -- "$file" || exit 1 ;;
                    esac
                done
            ' sh {} + > "$license"; then
                printf 'error: could not read the UUU license notices in %s.\n' "$source" >&2
                return 1
            fi
            ;;
        *)
            printf 'error: unsupported license source: %s\n' "$kind" >&2
            return 1
            ;;
    esac
    if [ ! -s "$license" ]; then
        printf 'error: license text is empty or missing: %s\n' "$source" >&2
        return 1
    fi
    printf 'Review the license below; press q to return to the acceptance question.\n' >&2
    LESS= less -Ps"Press q to exit | Space next page | b previous page" "$license" >&2
)

qct_confirm_license() {
    local name="$1" location="$2" accepted="$3" variable="$4" kind="$5" source="$6" answer
    printf '\n%s license: %s\n' "$name" "$location" >&2
    if [ "$accepted" = "1" ]; then
        printf '%s acceptance supplied via %s.\n' "$name" "$variable" >&2
        return 0
    fi
    if [ ! -t 0 ]; then
        printf 'error: review the license and explicitly set %s=1 for non-interactive use.\n' "$variable" >&2
        return 1
    fi
    qct_show_license "$kind" "$source" || return 1
    printf 'Have you read and accepted the %s license? [y/N] ' "$name" >&2
    IFS= read -r answer || return 1
    case "$answer" in
        y|Y|yes|YES|Yes) return 0 ;;
        *) printf 'error: %s license was not accepted.\n' "$name" >&2; return 1 ;;
    esac
}

qct_require_bsp_license() {
    local conf="$1" license="$2"
    if [ ! -f "$license" ]; then
        printf 'error: NXP BSP license not found: %s\n' "$license" >&2
        return 1
    fi
    if [ "${EULA:-}" = "1" ] ||
       { [ -f "$conf" ] && grep -Eq '^[[:space:]]*ACCEPT_FSL_EULA[[:space:]]*=[[:space:]]*["'\'']1["'\'']' "$conf"; }; then
        EULA=1
        return 0
    fi
    qct_confirm_license "NXP BSP" "$license" "${QCT_ACCEPT_NXP_BSP_LICENSE:-}" QCT_ACCEPT_NXP_BSP_LICENSE file "$license" || return 1
    EULA=1
}

qct_require_ap1302_license() {
    local conf="$1" license="https://github.com/ONSemiconductor/ap1302_binaries/raw/main/AP1302%20Software%20License%20Agreement.pdf"
    if [ "${QCT_AP1302_ACCEPTED:-}" = "1" ] ||
       { [ -f "$conf" ] && grep -Fqx '# QCT_AP1302_LICENSE_ACCEPTED=1' "$conf"; }; then
        QCT_AP1302_ACCEPTED=1
        return 0
    fi
    qct_confirm_license "onsemi AP1302" "$license" \
        "${QCT_ACCEPT_AP1302_LICENSE:-}" QCT_ACCEPT_AP1302_LICENSE pdf "$license" || return 1
    QCT_AP1302_ACCEPTED=1
}

qct_require_uuu_license() {
    local conf="$1" exe="$2" custom_notices="$3" reviewed_notices="$4" checksum location notices="$4"
    QCT_UUU_LICENSE_ID=1.5.233
    location="https://github.com/nxp-imx/mfgtools/tree/uuu_1.5.233 and $reviewed_notices"
    if [ -f "$exe" ]; then
        checksum=$(sha256sum "$exe") || return 1
        checksum=${checksum%% *}
        if [ "$checksum" != "a3c7241650c05dd6373a6aef086b34322c013103da729c1b446ec86694309939" ]; then
            if [ "$exe" != "$(dirname "$custom_notices")/uuu.exe" ]; then
                printf 'error: downloaded UUU checksum mismatch: %s\n' "$exe" >&2
                return 1
            fi
            if [ ! -s "$custom_notices/LICENSE" ]; then
                printf 'error: custom UUU requires its license and notices in %s\n' "$custom_notices" >&2
                return 1
            fi
            QCT_UUU_LICENSE_ID="custom-$checksum"
            location="$custom_notices"
            notices="$custom_notices"
        fi
    fi
    if [ "${QCT_UUU_ACCEPTED:-}" = "$QCT_UUU_LICENSE_ID" ] ||
       { [ -f "$conf" ] && grep -Fqx "# QCT_UUU_LICENSE_ACCEPTED=$QCT_UUU_LICENSE_ID" "$conf"; }; then
        QCT_UUU_ACCEPTED="$QCT_UUU_LICENSE_ID"
        return 0
    fi
    qct_confirm_license "UUU and its third-party components" "$location" \
        "${QCT_ACCEPT_UUU_LICENSE:-}" QCT_ACCEPT_UUU_LICENSE directory "$notices" || return 1
    QCT_UUU_ACCEPTED="$QCT_UUU_LICENSE_ID"
}

qct_require_security_license() {
    local conf="$1" license="https://raw.githubusercontent.com/nxp-imx-support/meta-nxp-security-reference-design/b9ddc151c452ae09232f5d5cb5c8e52a77617f6e/LICENSE.txt"
    if [ "${QCT_SECURITY_ACCEPTED:-}" = "1" ] ||
       { [ -f "$conf" ] && grep -Fqx '# QCT_NXP_SECURITY_LICENSE_ACCEPTED=b9ddc151c452ae09232f5d5cb5c8e52a77617f6e' "$conf"; }; then
        QCT_SECURITY_ACCEPTED=1
        return 0
    fi
    qct_confirm_license "NXP security reference design" "$license" \
        "${QCT_ACCEPT_NXP_SECURITY_LICENSE:-}" QCT_ACCEPT_NXP_SECURITY_LICENSE url "$license" || return 1
    QCT_SECURITY_ACCEPTED=1
}

qct_record_licenses() {
    local conf="$1"
    if [ ! -f "$conf" ]; then
        printf 'error: build configuration not found: %s\n' "$conf" >&2
        return 1
    fi
    if [ "${QCT_AP1302_ACCEPTED:-}" = "1" ]; then
        if ! grep -Fqx '# QCT_AP1302_LICENSE_ACCEPTED=1' "$conf"; then
            printf '\n# QCT_AP1302_LICENSE_ACCEPTED=1\n' >> "$conf" || return 1
        fi
        if ! grep -Fqx 'LICENSE_FLAGS_ACCEPTED:append = " ap1302"' "$conf"; then
            printf '%s\n' 'LICENSE_FLAGS_ACCEPTED:append = " ap1302"' >> "$conf" || return 1
        fi
    fi
    if [ -n "${QCT_UUU_ACCEPTED:-}" ] && ! grep -Fqx "# QCT_UUU_LICENSE_ACCEPTED=$QCT_UUU_ACCEPTED" "$conf"; then
        printf '\n# QCT_UUU_LICENSE_ACCEPTED=%s\n' "$QCT_UUU_ACCEPTED" >> "$conf" || return 1
    fi
    if [ "${QCT_SECURITY_ACCEPTED:-}" = "1" ] &&
       ! grep -Fqx '# QCT_NXP_SECURITY_LICENSE_ACCEPTED=b9ddc151c452ae09232f5d5cb5c8e52a77617f6e' "$conf"; then
        printf '\n# QCT_NXP_SECURITY_LICENSE_ACCEPTED=b9ddc151c452ae09232f5d5cb5c8e52a77617f6e\n' >> "$conf" || return 1
    fi
}

qct_fetch_uuu() (
    set -e
    dest=$1
    parent=$(dirname "$dest")
    mkdir -p "$parent"
    tmp=$(mktemp "$parent/.uuu.XXXXXXXX")
    trap 'rm -f -- "$tmp"' EXIT HUP INT TERM
    echo "Downloading UUU 1.5.233 to $dest"
    curl --fail --location --retry 2 \
        'https://github.com/nxp-imx/mfgtools/releases/download/uuu_1.5.233/uuu.exe' \
        -o "$tmp"
    echo "a3c7241650c05dd6373a6aef086b34322c013103da729c1b446ec86694309939  $tmp" | sha256sum --check
    mv -n -- "$tmp" "$dest"
)

qct_fetch_security_layer() (
    set -e
    dest=$1
    parent=$(dirname "$dest")
    mkdir -p "$parent"
    tmp=$(mktemp -d "$parent/.qct-security.XXXXXXXX")
    trap 'rm -rf -- "$tmp"' EXIT HUP INT TERM
    echo "Downloading NXP security reference design to $dest"
    git clone --quiet --branch scarthgap-6.6.23-2.0.0 \
        https://github.com/nxp-imx-support/meta-nxp-security-reference-design.git "$tmp/source"
    git -C "$tmp/source" checkout --quiet --detach b9ddc151c452ae09232f5d5cb5c8e52a77617f6e
    mv -T -n -- "$tmp/source" "$dest"
    if [ -e "$tmp/source" ]; then
        echo "error: NXP security destination appeared during download: $dest" >&2
        exit 1
    fi
)
