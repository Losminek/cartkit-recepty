#!/usr/bin/env bash
# Sestaví nepodepsané vydání vydani/r<N>/ z receptů v Nakupy a vytvoří deterministický manifest.json.
#
#   [MIN_APP=<versionCode>] NAKUPY_DIR=<klon vývojového repa> scripts/sestavit.sh <sequence> <keys/KEYID.pem>
#
# 1. Zdroj je shared/src/androidMain/assets/flyer/recipes/ v NAKUPY_DIR (bez manifest.json
#    a manifest.sig). Recepty i loga/ v datovém repu musí být v gitu čisté.
# 2. sequence musí být vyšší než vydání přibalené v APK (manifest v assets) i než všechna
#    vydání v adresáři vydani/. Hodnota se už nikdy nesmí použít znovu.
# 3. keyId se odvodí z veřejného klíče v keys/. Pro issuedAt má přednost SOURCE_DATE_EPOCH,
#    jinak se vezme pozdější z časů HEAD vývojového repa a posledního commitu měnícího loga/.
# 4. Manifest vytvoří `ReleaseCli manifest` (Gradle --offline): seřadí soubory, spočítá SHA-256
#    a velikosti a zvaliduje celou sadu stejným kódem jako aplikace.
#    MIN_APP určuje minAppVersionCode. Výchozí hodnota je minimum schématu 2 (10002).
# Skript nic nepodepisuje, nic nestahuje a nic nenahrává. Další krok: scripts/podepsat.sh.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=spolecne.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/spolecne.sh"

usage() {
    sed -n '4p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

[[ $# -eq 2 ]] || usage
sequence=$1 pubkey=$2
[[ $sequence =~ ^[1-9][0-9]{0,17}$ ]] || chyba "sequence musí být kladné celé číslo"
min_app=${MIN_APP-$SCHEMA_2_MIN_APP}
# ReleaseCli čte --min-app jako Kotlin Int.
if ! [[ $min_app =~ ^[1-9][0-9]{0,9}$ ]] || ((min_app < SCHEMA_2_MIN_APP || min_app > 2147483647)); then
    chyba "MIN_APP musí být celé číslo bez úvodní nuly v rozsahu $SCHEMA_2_MIN_APP až 2147483647"
fi
potrebuje openssl jq git sha256sum od python3
nakupy=${NAKUPY_DIR:?Nastav NAKUPY_DIR na kořen klonu vývojového repa CartKit}
zdroj=$nakupy/shared/src/androidMain/assets/flyer/recipes
[[ -d $zdroj ]] || chyba "v NAKUPY_DIR chybí $zdroj"

key=$(key_id "$pubkey")
[[ -f $keys_dir/$key.pem ]] || chyba "klíč $key není v $keys_dir (nejdřív ho přidej do keys/)"

# Zdroj musí odpovídat commitu, jinak vydání nejde dohledat.
stav=$(git --no-optional-locks -C "$nakupy" status --porcelain -- shared/src/androidMain/assets/flyer/recipes)
if [[ -n $stav ]]; then
    chyba "recepty v $zdroj mají necommitnuté změny"
fi
nakupy_commit=$(git -C "$nakupy" rev-parse HEAD)
stav_log=$(git --no-optional-locks -C "$repo_root" status --porcelain --untracked-files=all -- loga)
[[ -z $stav_log ]] || chyba "loga v $repo_root/loga mají necommitnuté změny"

# Monotónní sequence: nad APK i nad každým vydáním v repu.
apk_sequence=$(jq -er '.sequence | numbers' "$zdroj/manifest.json") || chyba "nelze přečíst sequence z APK manifestu"
((sequence > apk_sequence)) || chyba "sequence $sequence musí být vyšší než vydání v APK ($apk_sequence)"
shopt -s nullglob
for existujici in "$repo_root"/vydani/r*; do
    n=${existujici##*/r}
    [[ $n =~ ^[0-9]+$ ]] || continue
    ((sequence > n)) || chyba "sequence $sequence musí být vyšší než existující vydani/r$n"
done
shopt -u nullglob
cil=$repo_root/vydani/r$sequence
[[ ! -e $cil ]] || chyba "$cil už existuje"

epoch=${SOURCE_DATE_EPOCH:-}
if [[ -z $epoch ]]; then
    epoch=$(git -C "$nakupy" show -s --format=%ct "$nakupy_commit")
    logo_epoch=$(git -C "$repo_root" log -1 --format=%ct HEAD -- loga)
    [[ -n $logo_epoch ]] || chyba "chybí commit s adresářem loga/"
    if ((logo_epoch > epoch)); then
        epoch=$logo_epoch
    fi
fi
[[ $epoch =~ ^[0-9]+$ ]] || chyba "SOURCE_DATE_EPOCH musí být čas v celých sekundách od epochy"
issued=$(date -u -d "@$epoch" +%Y-%m-%dT%H:%M:%SZ)
work=$(pracovni_adresar)
stage=''
trap 'rm -rf -- "$work"; if [[ -n $stage ]]; then rm -rf -- "$stage"; fi' EXIT
mkdir -- "$work/sada"

shopt -s nullglob
soubory=("$zdroj"/*.json)
shopt -u nullglob
for f in "${soubory[@]}"; do
    name=${f##*/}
    [[ $name == manifest.json ]] && continue
    [[ -f $f && ! -L $f ]] || chyba "$f není obyčejný soubor"
    [[ $name =~ ^[a-z0-9-]{1,48}\.json$ ]] || chyba "nepovolené jméno souboru $name"
    cp -- "$f" "$work/sada/$name"
done
[[ -f $work/sada/chains.json ]] || chyba "ve zdroji chybí chains.json"

[[ ! -L $repo_root/loga && -d $repo_root/loga ]] || chyba "chybí adresář zdrojových log"
zpracuj_loga "$work/sada" --zdroj "$repo_root/loga"
release_cli manifest "$work/sada" "$sequence" "$issued" "$key" --min-app "$min_app"
[[ -f $work/sada/manifest.json ]] || chyba "ReleaseCli nevytvořil manifest.json"

mkdir -p -- "$repo_root/vydani"
stage=$(mktemp -d -- "$repo_root/vydani/.r$sequence.XXXXXX")
cp -- "$work/sada/"* "$stage/"
chmod --reference="$repo_root/vydani" "$stage"
mv -T -- "$stage" "$cil"
stage=''

echo "Sestaveno: $cil"
echo "  sequence=$sequence issuedAt=$issued keyId=$key minAppVersionCode=$min_app"
echo "  zdroj: vývojové repo CartKit @$nakupy_commit (zapiš do poznámek k vydání)"
echo "  manifest-sha256=$(sha256sum <"$cil/manifest.json" | cut -c1-64)"
echo "Zkontroluj soubory a pokračuj: scripts/podepsat.sh $cil <privátní-klíč.pem>"
