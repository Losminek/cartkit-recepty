#!/usr/bin/env bash
# Vygeneruje nový podpisový klíč Ed25519 pro vydání sady receptů.
#
#   scripts/novy-klic.sh [--bez-hesla] <cesta-k-privátnímu-klíči.pem>
#
# 1. Cílový adresář musí existovat a nesmí ležet v žádném git repozitáři (typicky šifrované
#    offline médium). Existující soubor se nepřepíše.
# 2. Privátní klíč vznikne s umask 077 (práva 0600). Výchozí je PKCS#8 šifrovaný heslem (scrypt,
#    AES-256-CBC); heslo si dvakrát vyžádá openssl. --bez-hesla uloží klíč nešifrovaný, ochranu
#    pak nese jen šifrování média.
# 3. Veřejný klíč se uloží do keys/<keyId>.pem v tomto repu. Vypíše se keyId a 32 B klíče
#    v hex (hodnoty pro seznam důvěryhodných klíčů v APK).
# Privátní klíč se nikdy nevypisuje. Nešifrovaná podoba existuje jen v rouře mezi dvěma
# procesy openssl, nezapisuje se na disk.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=spolecne.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/spolecne.sh"

usage() {
    sed -n '4p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

bez_hesla=0 cil=''
while [[ $# -gt 0 ]]; do
    case $1 in
        --bez-hesla) bez_hesla=1; shift ;;
        -h | --help) usage ;;
        -*) chyba "neznámá volba $1" ;;
        *) [[ -z $cil ]] || usage; cil=$1; shift ;;
    esac
done
[[ -n $cil ]] || usage
potrebuje openssl sha256sum od

adresar=$(dirname -- "$cil")
[[ -d $adresar ]] || chyba "adresář $adresar neexistuje"
if v_git_repu "$adresar"; then
    chyba "$adresar leží v git repozitáři; privátní klíč patří mimo repo (offline médium)"
fi
[[ ! -e $cil && ! -L $cil ]] || chyba "$cil už existuje; nic nepřepisuji"
[[ -d $keys_dir ]] || chyba "adresář veřejných klíčů $keys_dir neexistuje"

umask 077
if ((bez_hesla)); then
    openssl genpkey -algorithm ed25519 -out "$cil"
else
    openssl genpkey -algorithm ed25519 | openssl pkcs8 -topk8 -scrypt -v2 aes-256-cbc -out "$cil"
fi
chmod 600 -- "$cil"

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
# U šifrovaného klíče se openssl zeptá na heslo ještě jednou.
openssl pkey -in "$cil" -pubout -out "$work/public.pem"
id=$(key_id "$work/public.pem")
verejny=$keys_dir/$id.pem
[[ ! -e $verejny ]] || chyba "$verejny už existuje"
cp -- "$work/public.pem" "$verejny"
chmod 644 -- "$verejny"

echo "Privátní klíč: $cil (0600, nevypisuje se)"
echo "Veřejný klíč:  $verejny"
echo "keyId:         $id"
echo "Klíč (hex):    $(key_hex "$verejny")"
echo "Další kroky: zálohuj privátní klíč na druhé offline médium, doplň řádek do keys/README.md"
echo "a předej keyId a hex klíče do Nakupy (seznam důvěryhodných klíčů v APK), viz docs/podpis.md."
