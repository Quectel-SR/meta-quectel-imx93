#!/bin/bash

cst_has_pki() {
    [ -s "$1/crts/SRK_1_2_3_4_table.bin" ] &&
    [ -s "$1/crts/SRK1_sha256_secp256r1_v3_ca_crt.pem" ] &&
    [ -s "$1/keys/SRK1_sha256_secp256r1_v3_ca_key.pem" ]
}

cst_has_private_keys() {
    local file
    for file in "$1"/keys/*_key.pem "$1"/keys/*_key.der "$1"/keys/key_pass.txt; do
        [ ! -e "$file" ] || return 0
    done
    return 1
}

generate_cst_pki() (
    set -e
    source_cst=$1
    target=$2
    if [ -e "$target" ] || [ -L "$target" ]; then
        if ! cst_has_pki "$target" || [ ! -x "$target/linux64/bin/cst" ] ||
           [ ! -s "$target/keys/key_pass.txt" ] ||
           [ ! -f "$target/crts/SRK_1_2_3_4_fuse.bin" ] ||
           [ "$(stat -c %s "$target/crts/SRK_1_2_3_4_fuse.bin")" -ne 32 ]; then
            echo "error: incomplete generated PKI at $target; restore it or supply an explicit PKI" >&2
            exit 1
        fi
        echo "### Reusing local signing PKI: $target ###" >&2
        printf '%s\n' "$target"
        exit 0
    fi

    if ! command -v openssl >/dev/null; then
        echo "error: OpenSSL is required to generate signing keys" >&2
        exit 1
    fi
    for file in linux64/bin/cst linux64/bin/srktool keys/ahab_pki_tree.sh \
                ca/openssl.cnf ca/v3_ca.cnf ca/v3_usr.cnf csf_ahab.cfg; do
        if [ ! -s "$source_cst/$file" ]; then
            echo "error: CST tool/template is missing: $source_cst/$file" >&2
            exit 1
        fi
    done
    if [ ! -x "$source_cst/linux64/bin/cst" ] || [ ! -x "$source_cst/linux64/bin/srktool" ]; then
        echo "error: CST binaries are not executable in $source_cst" >&2
        exit 1
    fi
    umask 077
    mkdir -p "$(dirname "$target")"
    lock="$target.lock"
    if ! mkdir "$lock"; then
        echo "error: PKI generation is already locked at $lock; check the other build" >&2
        exit 1
    fi
    work=
    trap 'status=$?; if [ -n "$work" ]; then rm -rf -- "$work"; fi; rmdir -- "$lock"; exit "$status"' EXIT
    work=$(mktemp -d "$target.tmp.XXXXXX")
    echo "### Generating independent local signing PKI: $target ###" >&2
    mkdir -p "$work"/{keys,ca,crts}
    cp -a "$source_cst/linux64" "$work/"
    cp "$source_cst/keys/ahab_pki_tree.sh" "$work/keys/"
    cp "$source_cst/ca/"*.cnf "$work/ca/"
    cp "$source_cst/csf_ahab.cfg" "$work/"
    password=$(openssl rand -hex 32)
    printf '%s\n%s\n' "$password" "$password" > "$work/keys/key_pass.txt"
    unset password
    if ! (
        cd "$work/keys" || exit 1
        sh ./ahab_pki_tree.sh -existing-ca n -kt ecc -kl p256 -da sha256 -duration 10 -srk-ca y || exit 1
        cd "$work/crts" || exit 1
        "$work/linux64/bin/srktool" --ahab_ver 1 --digest sha256 --sign_digest sha256 \
            --table SRK_1_2_3_4_table.bin --efuses SRK_1_2_3_4_fuse.bin \
            --certs SRK1_sha256_secp256r1_v3_ca_crt.pem,SRK2_sha256_secp256r1_v3_ca_crt.pem,SRK3_sha256_secp256r1_v3_ca_crt.pem,SRK4_sha256_secp256r1_v3_ca_crt.pem
    ) > "$work/generation.log" 2>&1; then
        cat "$work/generation.log" >&2
        echo "error: CST PKI generation failed" >&2
        exit 1
    fi
    for name in CA1_sha256_secp256r1_v3_ca \
                SRK{1,2,3,4}_sha256_secp256r1_v3_ca \
                SGK{1,2,3,4}_1_sha256_secp256r1_v3_usr; do
        if ! grep -q '^-----BEGIN ENCRYPTED PRIVATE KEY-----' "$work/keys/${name}_key.pem"; then
            echo "error: generated encrypted key is missing or invalid: $name" >&2
            exit 1
        fi
        openssl pkey -in "$work/keys/${name}_key.pem" \
            -passin "file:$work/keys/key_pass.txt" -check -noout >/dev/null
        openssl x509 -in "$work/crts/${name}_crt.pem" -noout
    done
    openssl pkey -in "$work/keys/SRK1_sha256_secp256r1_v3_ca_key.pem" \
        -passin "file:$work/keys/key_pass.txt" -pubout -out "$work/keys/SRK1_public.pem"
    openssl x509 -in "$work/crts/SRK1_sha256_secp256r1_v3_ca_crt.pem" \
        -pubkey -noout -out "$work/crts/SRK1_public.pem"
    cmp "$work/keys/SRK1_public.pem" "$work/crts/SRK1_public.pem"
    if ! cst_has_pki "$work" || [ "$(stat -c %s "$work/crts/SRK_1_2_3_4_fuse.bin")" -ne 32 ]; then
        echo "error: generated PKI is incomplete" >&2
        exit 1
    fi
    rm "$work/generation.log"
    mv -nT "$work" "$target"
    if [ -d "$work" ]; then
        echo "error: PKI destination changed during generation: $target" >&2
        exit 1
    fi
    work=
    echo "### Back up this private CST tree securely; no eFuse has been programmed. ###" >&2
    printf '%s\n' "$target"
)
