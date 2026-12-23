#!/bin/bash
set -e

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cst="$script_dir/assets/cst"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

generate() {
    bash -c 'source "$1"; generate_cst_pki "$2" "$3"' \
        test "$script_dir/cst-pki.sh" "$1" "$2"
}

target=$(generate "$cst" "$work/pki")
test "$target" = "$work/pki"
test "$(find "$target/keys" -name '*_key.pem' | wc -l)" -eq 9
test "$(stat -c %s "$target/crts/SRK_1_2_3_4_fuse.bin")" -eq 32
test "$(stat -c %a "$target")" = 700
test "$(stat -c %a "$target/keys/key_pass.txt")" = 600
before=$(sha256sum "$target"/keys/*_key.pem "$target/keys/key_pass.txt" \
    "$target/crts/SRK_1_2_3_4_table.bin")
test "$(generate "$cst" "$target")" = "$target"
after=$(sha256sum "$target"/keys/*_key.pem "$target/keys/key_pass.txt" \
    "$target/crts/SRK_1_2_3_4_table.bin")
test "$before" = "$after"
echo "PASS: private PKI generation and unchanged reuse"

mkdir "$work/partial"
printf 'keep\n' > "$work/partial/marker"
if generate "$cst" "$work/partial" > "$work/error.log" 2>&1; then
    echo "FAIL: accepted a partial PKI" >&2
    exit 1
fi
grep -q 'incomplete generated PKI' "$work/error.log"
test "$(cat "$work/partial/marker")" = keep
echo "PASS: partial PKI is rejected without replacement"

mkdir -p "$work/bad-source"/{keys,ca}
ln -s "$cst/linux64" "$work/bad-source/linux64"
cp "$cst/ca/"*.cnf "$work/bad-source/ca/"
cp "$cst/csf_ahab.cfg" "$work/bad-source/"
printf '#!/bin/sh\nexit 1\n' > "$work/bad-source/keys/ahab_pki_tree.sh"
if generate "$work/bad-source" "$work/failed" > "$work/error.log" 2>&1; then
    echo "FAIL: accepted failed key generation" >&2
    exit 1
fi
grep -q 'CST PKI generation failed' "$work/error.log"
test ! -e "$work/failed"
test ! -e "$work/failed.lock"
test -z "$(find "$work" -maxdepth 1 -name 'failed.tmp.*')"
echo "PASS: generation failure leaves no partial PKI or lock"

mkdir "$work/locked.lock"
if generate "$cst" "$work/locked" > "$work/error.log" 2>&1; then
    echo "FAIL: ignored concurrent generation lock" >&2
    exit 1
fi
grep -q 'already locked' "$work/error.log"
test ! -e "$work/locked"
test -d "$work/locked.lock"
echo "PASS: existing generation lock is preserved and respected"
