# shellcheck shell=bash disable=SC2034  # proměnné používají skripty, které soubor načítají
# Společné funkce skriptů cartkit-recepty. Soubor se jen načítá (source), sám se nespouští.
# Limity manifestu, JSON a log odpovídají formátu sady v aplikaci CartKit (schéma 1 a 2).
# Při změně formátu aktualizuj i schema/ a záložní hodnoty pro samostatné spuštění loga.py.

shopt -s inherit_errexit

readonly MANIFEST_BYTES=65536     # 64 KiB, MANIFEST_BYTES
readonly SIGNATURE_BYTES=64        # Ed25519, RFC 8032 §5.1
readonly RECIPE_BYTES=262144       # 256 KiB na soubor, RECIPE_BYTES
readonly BUNDLE_BYTES=2097152      # 2 MiB soubory JSON, BUNDLE_BYTES
readonly BUNDLE_FILES=64           # BUNDLE_FILES
readonly LOGO_BYTES=65536          # 64 KiB na logo
readonly LOGO_FILES=48             # počet log v sadě
readonly LOGO_TOTAL=3145728        # 3 MiB na všechna loga
readonly SCHEMA_2_MIN_APP=10002    # CartKit 1.0.2
readonly SUPPORTED_SCHEMA=2        # schemaVersion, kterou zná aplikace
# DER SubjectPublicKeyInfo pro Ed25519 (RFC 8410): SEQUENCE, AlgorithmIdentifier id-Ed25519, BIT STRING.
readonly ED25519_SPKI_PREFIX=302a300506032b6570032100

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
# Adresář veřejných klíčů. Proměnná slouží jen testům mimo repo.
keys_dir=${CARTKIT_KEYS_DIR:-"$repo_root/keys"}

chyba() {
    echo "chyba: $*" >&2
    exit 1
}

potrebuje() {
    local cmd
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null || chyba "chybí příkaz $cmd"
    done
}

zpracuj_loga() {
    python3 -I "$repo_root/scripts/loga.py" --max-bytes "$LOGO_BYTES" \
        --max-files "$LOGO_FILES" --max-total "$LOGO_TOTAL" "$@"
}

velikost() {
    local n
    n=$(wc -c <"$1")
    echo $((n))
}

# Vrátí 0, pokud cesta (adresář) leží uvnitř git repozitáře nebo pracovního stromu.
v_git_repu() {
    local d
    d=$(cd -- "$1" && pwd -P) || chyba "adresář $1 neexistuje"
    if command -v git >/dev/null && git -C "$d" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        return 0
    fi
    while :; do
        [[ -e $d/.git ]] && return 0
        [[ $d == / ]] && return 1
        d=$(dirname -- "$d")
    done
}

# Ověří, že soubor je PEM veřejného klíče Ed25519 ve tvaru, který přijme i ReleaseCli
# (jeden blok PUBLIC KEY, DER s pevnou hlavičkou RFC 8410), a vypíše keyId:
# prvních 8 B SHA-256 nad 32 B surového klíče jako 16 hex znaků (RecipeCrypto.keyId).
key_id() {
    local pem=$1 der lines
    [[ -f $pem && ! -L $pem ]] || chyba "$pem není obyčejný soubor"
    (($(velikost "$pem") <= 4096)) || chyba "$pem je větší než 4 KiB"
    mapfile -t lines <"$pem"
    [[ ${#lines[@]} -eq 3 && ${lines[0]} == '-----BEGIN PUBLIC KEY-----' &&
        ${lines[2]} == '-----END PUBLIC KEY-----' ]] ||
        chyba "$pem není PEM veřejného klíče Ed25519 (3 řádky, LF, BEGIN PUBLIC KEY)"
    der=$(openssl pkey -pubin -in "$pem" -outform DER | od -An -v -tx1 | tr -d ' \n')
    [[ ${#der} -eq 88 && ${der:0:24} == "$ED25519_SPKI_PREFIX" ]] ||
        chyba "$pem není veřejný klíč Ed25519"
    openssl pkey -pubin -in "$pem" -outform DER | tail -c 32 | sha256sum | cut -c1-16
}

# 32 B veřejného klíče jako 64 hex znaků (hodnota pro seznam klíčů v APK).
key_hex() {
    openssl pkey -pubin -in "$1" -outform DER | tail -c 32 | od -An -v -tx1 | tr -d ' \n'
    echo
}

# Spustí ReleaseCli z Nakupy (zadání 04) přes Gradle bez sítě. Cesty v --args nesmí obsahovat
# mezery ani uvozovky, proto volající předává jen cesty z mktemp. Prostředí (JDK 21, SDK) podle
# docs/toolchain.md v Nakupy.
release_cli() {
    local nakupy=${NAKUPY_DIR:?Nastav NAKUPY_DIR na kořen klonu vývojového repa CartKit}
    local arg
    [[ -x $nakupy/gradlew ]] || chyba "NAKUPY_DIR=$nakupy neobsahuje gradlew"
    for arg in "$@"; do
        [[ $arg =~ ^[A-Za-z0-9/._:+-]+$ ]] || chyba "argument pro ReleaseCli obsahuje nepovolený znak: $arg"
    done
    local dist_url dist version base gradle cache_id
    dist_url=$(sed -n 's/^distributionUrl=//p' "$nakupy/gradle/wrapper/gradle-wrapper.properties")
    dist_url=${dist_url//\\:/:}
    dist=${dist_url##*/}
    [[ $dist =~ ^gradle-([0-9][0-9.]*)-(bin|all)\.zip$ ]] || chyba "neznámá distribuce Gradlu: $dist"
    version=${BASH_REMATCH[1]}
    # Gradle Wrapper identifikuje adresář distribuce pomocí MD5(URL) v soustavě 36.
    cache_id=$(python3 -I - "$dist_url" <<'PYTHON'
import hashlib
import sys
number = int.from_bytes(hashlib.md5(sys.argv[1].encode(), usedforsecurity=False).digest(), "big")
digits = ""
while number:
    number, digit = divmod(number, 36)
    digits = "0123456789abcdefghijklmnopqrstuvwxyz"[digit] + digits
print(digits or "0")
PYTHON
    )
    base=${GRADLE_USER_HOME:-$HOME/.gradle}/wrapper/dists/${dist%.zip}/$cache_id
    gradle=$base/gradle-$version/bin/gradle
    # Wrapper bez cache stahuje i s --offline. Spusť přímo již rozbalenou distribuci.
    [[ -f $base/$dist.ok && -x $gradle ]] || chyba "v $base chybí lokálně instalovaná distribuce $dist pro offline sestavení"
    (cd -- "$nakupy" && "$gradle" --offline --no-daemon --quiet --dependency-verification strict \
        :shared:jvmRun --args="$*")
}

# Vytvoří pracovní adresář bez mezer (kvůli --args Gradlu) a vypíše jeho cestu.
pracovni_adresar() {
    local work
    work=$(mktemp -d)
    [[ $work =~ ^[A-Za-z0-9/._-]+$ ]] || {
        rm -rf -- "$work"
        chyba "dočasný adresář $work obsahuje nepovolený znak, nastav TMPDIR"
    }
    echo "$work"
}
