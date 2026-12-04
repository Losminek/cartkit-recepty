# Formát sady receptů

Popis odpovídá kódu aplikace CartKit k 2026-12-04 (interpret receptů a podepsaná vydání,
zadání 04). Závazný je kód aplikace. Tento popis slouží autorům receptů a ověřovatelům.
Při rozporu platí kód a popis se opraví.

| Část | Verze | Pole | Popis |
|---|---|---|---|
| Obálka vydání | `format: 1` | `manifest.json` | [manifest.md](manifest.md) |
| Gramatika receptů | `schemaVersion: 1` | `manifest.json` i každý recept | [recept.md](recept.md) |
| Katalog řetězců | (součást `schemaVersion: 1`) | `chains.json` | [recept.md §1](recept.md#1-katalog-chainsjson) |

- `format` mění tvar obálky (manifest, podpis). Nová hodnota znamená nekompatibilní změnu
  a aplikace ji odmítne jako `SCHEMA`.
- `schemaVersion` je verze gramatiky receptů. Aplikace přijme sadu jen do verze, kterou zná.
  Vyšší verzi odmítne jako `NEWER_APP` a dál používá poslední přijatou sadu. Volitelné pole
  manifestu `minAppVersionCode` umožní vázat sadu na minimální verzi aplikace.
- `sequence` je číslo vydání, nezávislé na obou verzích (viz [manifest.md](manifest.md)).

## Vydání jako celek

Vydání `r<N>` tvoří přesně tyto soubory, všechny v jednom plochém adresáři (a jako assety
jednoho GitHub release):

```text
manifest.json      obálka: číslo vydání, klíč, verze, seznam souborů s délkou a SHA-256
manifest.sig       podpis Ed25519 nad přesnými bajty manifest.json (64 B, surový tvar RFC 8032)
chains.json        katalog 10 známých řetězců (povinný)
<recept>.json      recepty řetězců a sdílené šablony (např. publitas.json)
```

Nic dalšího ve vydání být nesmí. Každý recept a každá šablona musí být použitá aspoň jedním
řetězcem z katalogu.

## Limity (uplatňují se před parsováním)

| Limit | Hodnota |
|---|---|
| `manifest.json` | nejvýš 64 KiB |
| `manifest.sig` | přesně 64 B |
| počet souborů v manifestu | nejvýš 64 |
| jeden soubor | nejvýš 256 KiB |
| recept složený se šablonou | nejvýš 256 KiB dohromady |
| celá sada | nejvýš 2 MiB |
| hloubka JSON receptu | 16 |
| kroků programu v receptu | nejvýš 64 ve všech fázích dohromady |
| jmen (parametry + proměnné) | nejvýš 32 |
| délka parametru a šablony hodnoty | nejvýš 2 048 znaků |
| URL | nejvýš 8 192 znaků, jen HTTPS |
| důvěryhodných klíčů v APK | nejvýš 4 |
