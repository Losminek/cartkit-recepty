#!/usr/bin/env bash
# Podepíše manifest.json vydání privátním klíčem Ed25519 a výsledek hned ověří.
#
#   scripts/podepsat.sh [--ano] <adresář-vydání> <privátní-klíč.pem>
#
# 1. Privátní klíč musí ležet mimo git repozitář a nesmí být čitelný pro skupinu ani ostatní.
# 2. Skript ukáže, co se podepisuje (sequence, issuedAt, keyId, soubory) a čeká na potvrzení
#    (--ano potvrzení přeskočí).
# 3. Podpis: openssl pkeyutl -sign -rawin nad přesnými bajty manifest.json (RFC 8032, bez
#    předhashování). Heslo klíče si vyžádá openssl sám, skript ho nikdy nevidí.
# 4. scripts/overit.sh proti keys/*.pem (s NAKUPY_DIR i ReleaseCli verify). Pokud ověření
#    selže, manifest.sig se smaže.
# Skript nikdy nevypisuje ani nekopíruje privátní klíč a nic nenahrává.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=spolecne.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/spolecne.sh"

usage() {
    sed -n '4p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

ano=0
args=()
while [[ $# -gt 0 ]]; do
    case $1 in
        --ano) ano=1; shift ;;
        -h | --help) usage ;;
        -*) chyba "neznámá volba $1" ;;
        *) args+=("$1"); shift ;;
    esac
done
[[ ${#args[@]} -eq 2 ]] || usage
dir=${args[0]} key=${args[1]}
potrebuje openssl jq stat

manifest=$dir/manifest.json
sig=$dir/manifest.sig
[[ -f $manifest && ! -L $manifest ]] || chyba "v $dir chybí manifest.json (nejdřív scripts/sestavit.sh)"
[[ ! -e $sig ]] || chyba "$sig už existuje; podpis se nepřepisuje (vydání sestav znovu s novou sequence)"
(($(velikost "$manifest") <= MANIFEST_BYTES)) || chyba "manifest.json je větší než 64 KiB"

[[ -f $key && ! -L $key ]] || chyba "privátní klíč $key není obyčejný soubor"
if v_git_repu "$(dirname -- "$key")"; then
    chyba "privátní klíč leží v git repozitáři; patří na offline médium mimo repo"
fi
mode=$(stat -c '%a' -- "$key")
(((8#$mode & 8#077) == 0)) || chyba "privátní klíč má práva $mode; nastav chmod 600"

echo "Podepisuje se $manifest"
jq -r '"  sequence=\(.sequence) issuedAt=\(.issuedAt) keyId=\(.keyId) schemaVersion=\(.schemaVersion)",
       (.files[] | "  \(.path)  \(.size) B  \(.sha256)")' "$manifest"
echo "  manifest-sha256=$(sha256sum <"$manifest" | cut -c1-64)"
if ((!ano)); then
    read -r -p "Podepsat? [a/N] " odpoved
    [[ $odpoved == a || $odpoved == A ]] || chyba "zrušeno"
fi

tmp=$(mktemp -- "$dir/.manifest.sig.XXXXXX")
trap 'rm -f -- "$tmp"' EXIT
openssl pkeyutl -sign -rawin -inkey "$key" -in "$manifest" -out "$tmp"
(($(velikost "$tmp") == SIGNATURE_BYTES)) || chyba "podpis nemá 64 B; je klíč Ed25519?"
mv -- "$tmp" "$sig"

if ! "$repo_root/scripts/overit.sh" "$dir"; then
    rm -f -- "$sig"
    chyba "ověření selhalo, manifest.sig byl smazán (patří klíč do keys/? sedí keyId v manifestu?)"
fi
echo "Podepsáno a ověřeno: $sig"
