#!/bin/sh

set -eux

# See: https://gist.github.com/williamdes/0d49288fecf83bf491cc1e6366ae7c30
KEY_ID="C4D91FDFCEF6B4A3C653FD7890A0EF1B8251A889"

ME=$(realpath $(dirname $0))
ORIG_GNUPGHOME="${GNUPGHOME:-$HOME/.gnupg}"

CMD_GPG_EXPORT="gpg --with-fingerprint --with-keygrip --keyid-format long --armor --export --export-options export-local-sigs,export-clean ${KEY_ID}"

LC_ALL=C.UTF-8 $CMD_GPG_EXPORT > $ME/public-key.asc

{
	echo "Exported using: $CMD_GPG_EXPORT"
	echo
	echo "gpg --refresh-keys"
	echo "gpg -v --check-signatures $KEY_ID"
} > $ME/public-key.asc.txt

# Check the exported file in a throwaway GNUPGHOME, so the listing describes
# public-key.asc and not self-signatures still sitting in the local keyring.
TMPDIR_GPG=$(mktemp -d)
trap 'rm -rf "$TMPDIR_GPG"' EXIT
GNUPGHOME="$TMPDIR_GPG"
export GNUPGHOME
chmod 700 "$GNUPGHOME"
printf 'trust-model tofu+pgp\nwith-keygrip\nkeyid-format long\n' > "$GNUPGHOME/gpg.conf"

# Bring the other public keys along so third-party signatures can be checked.
# The exported key itself is left out and comes only from public-key.asc.
gpg --homedir "$ORIG_GNUPGHOME" --list-keys --with-colons \
	| awk -F: '$1 == "pub" { want = 1; next } want && $1 == "fpr" { print $10; want = 0 }' \
	| grep -vx "$KEY_ID" \
	| while IFS= read -r fpr; do gpg --homedir "$ORIG_GNUPGHOME" --export "$fpr"; done > "$TMPDIR_GPG/other-keys.gpg"

if [ -s "$TMPDIR_GPG/other-keys.gpg" ]; then
	gpg --batch --import "$TMPDIR_GPG/other-keys.gpg" 2>/dev/null
fi
gpg --batch --import $ME/public-key.asc 2>/dev/null
printf '%s:6:\n' "$KEY_ID" | gpg --batch --import-ownertrust 2>/dev/null

LC_ALL=C.UTF-8 gpg -v --check-signatures ${KEY_ID} >> $ME/public-key.asc.txt
