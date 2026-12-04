# manifest.json a manifest.sig (format 1)

## Podpis

- Algoritmus: Ed25519 (RFC 8032), čistá varianta bez předhashování (ne Ed25519ph).
- Podepisují se **přesné bajty** souboru `manifest.json` včetně koncového `\n`. Aplikace podpis
  ověří dřív, než manifest začne číst.
- `manifest.sig` obsahuje 64 B surového podpisu, žádné base64 ani PEM.
- Vytvoření: `openssl pkeyutl -sign -rawin -inkey <klíč.pem> -in manifest.json -out manifest.sig`.
- Aplikace zkouší klíče z APK. Klíče označené jako revokované zkouší až nakonec, a pokud podpis
  sedí na revokovaný klíč, odmítne vydání jako `REVOKED`.

## Pole

Manifest je jeden objekt JSON v UTF-8. Platí úzká gramatika: povolené hodnoty jsou řetězec,
celé číslo (bez desetinné tečky a exponentu) a `null`. Duplicitní klíče, neznámá pole,
chybějící povinná pole a chybné typy znamenají odmítnutí (`SCHEMA`).

| Pole | Typ | Povinné | Pravidlo |
|---|---|---|---|
| `format` | celé číslo | ano | `1` |
| `sequence` | celé číslo | ano | `>= 1`, monotónní číslo vydání (viz níže) |
| `issuedAt` | řetězec | ano | čas vydání v UTC, `YYYY-MM-DDThh:mm:ss[.zlomek]Z` |
| `keyId` | řetězec | ano | 16 hex znaků (prvních 8 B SHA-256 veřejného klíče) a musí odpovídat klíči, kterým podpis skutečně prošel. Hodnota `"apk"` je jen pro nepodepsanou sadu v APK |
| `schemaVersion` | celé číslo | ano | `>= 1` a nejvýš verze, kterou aplikace zná (dnes `1`) |
| `minAppVersionCode` | celé číslo | ne | `>= 1`; starší aplikace sadu odmítne jako `NEWER_APP` |
| `files` | pole | ano | seznam souborů vydání, viz níže |

Položka `files[]`:

| Pole | Typ | Pravidlo |
|---|---|---|
| `path` | řetězec | `[a-z0-9-]{1,48}\.json`, ne `manifest.json`, bez adresářů, unikátní |
| `size` | celé číslo | délka v bajtech, `0`–`262144` |
| `sha256` | řetězec | SHA-256 obsahu, 64 malých hex znaků |

Mezi soubory musí být `chains.json`. Součet `size` je nejvýš 2 MiB.

## Tvar, jaký vytváří nástroj vydání

`ReleaseCli manifest` (volá ho `scripts/sestavit.sh`) zapisuje manifest deterministicky:
kompaktní JSON na jednom řádku s koncovým `\n`, pole v pořadí `format`, `sequence`,
`issuedAt`, `keyId`, `schemaVersion`, `files` a soubory seřazené podle `path`.
Aplikace pořadí nevyžaduje, ale stejný vstup vždy dá stejné bajty a tím i stejný podpis.

```json
{"format":1,"sequence":2,"issuedAt":"2026-12-04T10:00:00Z","keyId":"0123456789abcdef","schemaVersion":1,"files":[{"path":"chains.json","sha256":"…","size":1312},{"path":"lidl.json","sha256":"…","size":1596}]}
```

## sequence a hranice vydání

- Každé vydání má `sequence` vyšší než všechna předchozí. Číslo se **nikdy nepoužije znovu**,
  ani po smazaném draftu, pokud už bylo podepsané.
- Tag GitHub release je `r<sequence>` (např. `r2`).
- Aplikace přijme jen vydání vyšší než sada v APK a nejméně rovné nejvyššímu přijatému.
  Stejné `sequence` s jiným otiskem manifestu odmítne jako `EQUIVOCATION`, nižší jako `OLDER`.
- Sada přibalená v prvním APK má `sequence: 1` a `keyId: "apk"` bez podpisu. První podepsané
  vydání je proto `r2`. Další verze APK přibalí přesné bajty posledního podepsaného vydání
  včetně jeho `sequence` a `keyId`.
- Vrácení obsahu na starší stav je nové vydání s vyšším `sequence` a starým obsahem.

## Diagnostika aplikace

Kódy odmítnutí: `LIMIT`, `SIGNATURE`, `REVOKED`, `KEY_MISMATCH`, `CONFIGURATION`, `SCHEMA`,
`NEWER_APP`, `OLDER`, `EQUIVOCATION`, `PATH`, `HASH`, `COMPLETENESS`, `VALIDATION`,
`STORAGE`. `scripts/overit.sh` používá stejné názvy u chyb, které umí poznat.
