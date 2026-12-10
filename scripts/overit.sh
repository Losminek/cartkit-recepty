#!/usr/bin/env bash
# Ověří vydání sady receptů: podpis Ed25519 nad přesnými bajty manifest.json, tvar manifestu,
# úplnost adresáře, velikosti a SHA-256 všech souborů, odkazy a hlavičky log.
#
#   scripts/overit.sh [--sequence N] [--klic VEREJNY.pem]... <adresář-vydání>
#
# Bez --klic zkouší všechny klíče keys/*.pem. Podpis klíčem z keys/revokovane/ skončí chybou.
# S proměnnou NAKUPY_DIR navíc spustí `ReleaseCli verify` z Nakupy přes Gradle --offline:
# stejný kód jako v aplikaci, včetně validace receptů a katalogu chains.json.
# Bez NAKUPY_DIR jde jen o nezávislou kontrolu obálky a log. Obsah receptů
# tím ověřený není. Tuto variantu používá workflow, protože vývojové repo je soukromé.
# Skript nic nestahuje a mimo dočasný adresář nic nezapisuje.
set -euo pipefail

# shellcheck source-path=SCRIPTDIR source=spolecne.sh
source "$(dirname -- "${BASH_SOURCE[0]}")/spolecne.sh"

usage() {
    sed -n '5p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
}

sequence='' dir=''
klice=() revokovane=()
while [[ $# -gt 0 ]]; do
    case $1 in
        --sequence) sequence=${2:?}; shift 2 ;;
        --klic) klice+=("${2:?}"); shift 2 ;;
        -h | --help) usage ;;
        -*) chyba "neznámá volba $1" ;;
        *) [[ -z $dir ]] || usage; dir=$1; shift ;;
    esac
done
[[ -n $dir ]] || usage
[[ -z $sequence || $sequence =~ ^[1-9][0-9]{0,17}$ ]] || chyba "--sequence musí být kladné celé číslo"
potrebuje openssl jq sha256sum od find sort python3
[[ -d $dir && ! -L $dir ]] || chyba "$dir není adresář"

manifest=$dir/manifest.json
sig=$dir/manifest.sig

# 1. Obálka: limity před čímkoli dalším (jako BundleVerifier).
[[ -f $manifest && ! -L $manifest ]] || chyba "COMPLETENESS: chybí manifest.json"
[[ -f $sig && ! -L $sig ]] || chyba "COMPLETENESS: chybí manifest.sig"
(($(velikost "$manifest") <= MANIFEST_BYTES)) || chyba "LIMIT: manifest.json je větší než 64 KiB"
(($(velikost "$sig") == SIGNATURE_BYTES)) || chyba "LIMIT: manifest.sig nemá přesně 64 B"

# 2. Podpis. Nejdřív platné klíče, revokované jen pro diagnostiku (jako aplikace).
vychozi_klice=0
if ((${#klice[@]} == 0)); then
    vychozi_klice=1
    shopt -s nullglob
    klice=("$keys_dir"/*.pem)
    revokovane=("$keys_dir"/revokovane/*.pem)
    shopt -u nullglob
fi
((${#klice[@]} > 0)) || chyba "CONFIGURATION: v $keys_dir není žádný veřejný klíč"

declare -A platne_id=()
podepsal='' podepsal_pem=''
for pem in "${klice[@]}"; do
    id=$(key_id "$pem")
    [[ -z ${platne_id[$id]:-} ]] || chyba "CONFIGURATION: duplicitní keyId $id"
    platne_id[$id]=1
    if ((vychozi_klice)) && [[ ${pem##*/} != "$id.pem" ]]; then
        chyba "CONFIGURATION: $pem se má jmenovat $id.pem"
    fi
    if [[ -z $podepsal ]] &&
        openssl pkeyutl -verify -pubin -inkey "$pem" -rawin -in "$manifest" -sigfile "$sig" >/dev/null 2>&1; then
        podepsal=$id
        podepsal_pem=$pem
    fi
done
for pem in "${revokovane[@]}"; do
    id=$(key_id "$pem")
    [[ -z ${platne_id[$id]:-} ]] || chyba "CONFIGURATION: klíč $id je platný i revokovaný"
    if [[ -z $podepsal ]] &&
        openssl pkeyutl -verify -pubin -inkey "$pem" -rawin -in "$manifest" -sigfile "$sig" >/dev/null 2>&1; then
        chyba "REVOKED: manifest podepsal revokovaný klíč $id"
    fi
done
[[ -n $podepsal ]] || chyba "SIGNATURE: podpis neodpovídá žádnému klíči"

# 3. Manifest: jedna hodnota JSON, bez duplicitních klíčů, přesná pole a typy (BundleVerifier.header,
#    VerifiedHeader.files). jq nepozná zápis čísla (1 vs. 1.0); to ověří až ReleaseCli.
duplicitni=$(jq -c --stream 'select(length == 2) | .[0]' "$manifest" | sort | uniq -d)
[[ -z $duplicitni ]] || chyba "SCHEMA: duplicitní klíč v manifestu: $duplicitni"

jq -e -s --arg kid "$podepsal" --argjson schema "$SUPPORTED_SCHEMA" \
    --argjson minapp "$SCHEMA_2_MIN_APP" --argjson maxfiles "$BUNDLE_FILES" \
    --argjson maxfile "$RECIPE_BYTES" --argjson maxtotal "$BUNDLE_BYTES" \
    --argjson logobytes "$LOGO_BYTES" --argjson logofiles "$LOGO_FILES" --argjson logototal "$LOGO_TOTAL" '
    def logo: test("\\Alogo-[a-z0-9-]{1,40}\\.(png|webp)\\z");
    def jsonfile: test("\\A[a-z0-9-]{1,48}\\.json\\z") and . != "manifest.json";
    def int: type == "number" and . == floor;
    length == 1 and (.[0] |
        type == "object"
        and ((keys - ["minAppVersionCode"]) == ["files", "format", "issuedAt", "keyId", "schemaVersion", "sequence"])
        and .format == 1
        and (.schemaVersion | int) and .schemaVersion >= 1 and .schemaVersion <= $schema
        and ((has("minAppVersionCode") | not) or (.minAppVersionCode | int and . >= 1))
        and (.schemaVersion != 2 or .minAppVersionCode >= $minapp)
        and (.sequence | int) and .sequence >= 1
        and .keyId == $kid
        and (.issuedAt | type == "string"
            and test("\\A[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](\\.[0-9]+)?Z\\z"))
        and (.files | type == "array")
        and (.schemaVersion as $v | all(.files[].path;
            type == "string" and (jsonfile or ($v == 2 and logo))))
        and all(.files[];
            type == "object" and keys == ["path", "sha256", "size"]
            and (.sha256 | type == "string" and test("\\A[0-9a-f]{64}\\z"))
            and (.size | int) and .size >= 0 and .size <= (if (.path | logo) then $logobytes else $maxfile end))
        and ([.files[].path] | length == (unique | length))
        and any(.files[]; .path == "chains.json")
        and ([.files[] | select(.path | jsonfile)] |
            length <= $maxfiles and (map(.size) | add // 0) <= $maxtotal)
        and ([.files[] | select(.path | logo)] |
            length <= $logofiles and (map(.size) | add // 0) <= $logototal)
    )' "$manifest" >/dev/null || chyba "SCHEMA: manifest neodpovídá formátu 1 (viz schema/manifest.md)"

man_sequence=$(jq -r '.sequence' "$manifest")
man_issued=$(jq -r '.issuedAt' "$manifest")
if [[ -n $sequence && $man_sequence != "$sequence" ]]; then
    chyba "sequence v manifestu je $man_sequence, očekáváno $sequence"
fi

# 4. Adresář obsahuje přesně manifest, podpis a soubory z manifestu, nic dalšího.
ocekavane=$( {
    printf '%s\n' manifest.json manifest.sig
    jq -r '.files[].path' "$manifest"
} | LC_ALL=C sort)
pritomne=$(find "$dir" -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort)
[[ $pritomne == "$ocekavane" ]] ||
    chyba "COMPLETENESS: obsah adresáře neodpovídá manifestu"$'\n'"$(diff <(echo "$ocekavane") <(echo "$pritomne") || true)"

# 5. Délky a SHA-256.
pocet=0
while IFS=$'\t' read -r path size hash; do
    file=$dir/$path
    [[ -f $file && ! -L $file ]] || chyba "COMPLETENESS: $path není obyčejný soubor"
    (($(velikost "$file") == size)) || chyba "COMPLETENESS: $path má jinou délku než v manifestu"
    skutecny=$(sha256sum <"$file" | cut -c1-64)
    [[ $skutecny == "$hash" ]] || chyba "HASH: $path neodpovídá SHA-256 v manifestu"
    pocet=$((pocet + 1))
done < <(jq -r '.files[] | [.path, (.size | tostring), .sha256] | @tsv' "$manifest")

if jq -e '.schemaVersion == 2' "$manifest" >/dev/null; then
    zpracuj_loga "$dir"
fi

manifest_sha=$(sha256sum <"$manifest" | cut -c1-64)
echo "OK obálka: sequence=$man_sequence issuedAt=$man_issued keyId=$podepsal souborů=$pocet manifest-sha256=$manifest_sha"

# 6. Volitelně plná kontrola kódem aplikace (validace receptů, katalogu a hranice vůči APK).
if [[ -n ${NAKUPY_DIR:-} ]]; then
    work=$(pracovni_adresar)
    trap 'rm -rf -- "$work"' EXIT
    mkdir -- "$work/sada"
    while IFS= read -r name; do
        cp -- "$dir/$name" "$work/sada/$name"
    done <<<"$ocekavane"
    cp -- "$podepsal_pem" "$work/klic.pem"
    release_cli verify "$work/sada" "$work/klic.pem"
    echo "OK ReleaseCli verify (Nakupy: $(git -C "$NAKUPY_DIR" rev-parse --short HEAD 2>/dev/null || echo neznámý commit))"
else
    echo "Pozn.: bez NAKUPY_DIR se obsah receptů nevalidoval (ověřena obálka a případná loga)."
fi
