# Formát sady receptů

Popis odpovídá kódu aplikace CartKit 1.0.2 (D44). Závazný je kód aplikace. Tento popis slouží autorům receptů a ověřovatelům.
Při rozporu platí kód a popis se opraví.

| Část | Verze | Pole | Popis |
|---|---|---|---|
| Obálka vydání | `format: 1` | `manifest.json` | [manifest.md](manifest.md) |
| Gramatika receptů | `schemaVersion: 1` | každý recept | [recept.md](recept.md) |
| Schéma sady | `schemaVersion: 1` nebo `2` | `manifest.json` | [manifest.md](manifest.md) |

- `format` mění tvar obálky (manifest, podpis). Nová hodnota znamená nekompatibilní změnu
  a aplikace ji odmítne jako `SCHEMA`.
- `schemaVersion` v manifestu určuje formát katalogu a povolené soubory. Aplikace přijme sadu jen do verze, kterou zná.
  Vyšší verzi odmítne jako `NEWER_APP` a dál používá poslední přijatou sadu. Ve schématu 2 je
  `minAppVersionCode` povinné a má hodnotu alespoň 10002. CartKit 1.0.1 proto r2 odmítne
  už v hlavičce před stažením souborů a dál používá přibalenou sadu.
- `sequence` je číslo vydání, nezávislé na obou verzích (viz [manifest.md](manifest.md)).

## Vydání jako celek

Vydání `r<N>` tvoří přesně tyto soubory, všechny v jednom plochém adresáři (a jako assety
jednoho GitHub release):

```text
manifest.json      obálka: číslo vydání, klíč, verze, seznam souborů s délkou a SHA-256
manifest.sig       podpis Ed25519 nad přesnými bajty manifest.json (64 B, surový tvar RFC 8032)
chains.json        povinný katalog, v r2 má 40 řetězců
<jméno>.json       recepty, sdílené šablony a seznamy prodejen
logo-<id>.png      volitelné logo odkazované katalogem (schéma 2 připouští také .webp)
```

Nic dalšího ve vydání být nesmí. Každý recept a každá šablona musí být použitá aspoň jedním
řetězcem z katalogu.

## Katalog ve schématu 2

Každá položka má povinné `chainId` známé aplikaci. Volitelná pole jsou `webUrl`,
`recipe`, `stores`, `kupiUrl` a `logo`. Například `{"chainId":"coop","logo":"logo-coop.png"}`
odkazuje na soubor v kořeni vydání. Množina odkazovaných log musí přesně odpovídat
souborům log v manifestu. Bez loga lze pole vynechat nebo použít `null`.
Pro JIP sestavení pole vynechá a aplikace zobrazí barvu a iniciálu.
`barva_dlazdice` ze zdrojového TSV není pole katalogu. Starší schéma 1 používá
`logoUrl` a pevný katalog deseti řetězců. [Katalog ve schématu 1](recept.md#1-katalog-chainsjson)

## Limity (uplatňují se před parsováním)

| Limit | Hodnota |
|---|---|
| `manifest.json` | nejvýš 64 KiB |
| `manifest.sig` | přesně 64 B |
| počet souborů JSON v seznamu `files` | nejvýš 64 |
| jeden soubor JSON | nejvýš 256 KiB |
| recept složený se šablonou | nejvýš 256 KiB dohromady |
| všechny soubory JSON v seznamu `files` | nejvýš 2 MiB |
| loga ve schématu 2 | nejvýš 48 souborů, 64 KiB na logo, 3 MiB dohromady |
| rozměry PNG nebo WebP | 1–1024 px na každé ose, přípona podle signatury |
| hloubka JSON receptu | 16 |
| kroků programu v receptu | nejvýš 64 ve všech fázích dohromady |
| jmen (parametry + proměnné) | nejvýš 32 |
| délka parametru a šablony hodnoty | nejvýš 2 048 znaků |
| URL | nejvýš 8 192 znaků, jen HTTPS |
| důvěryhodných klíčů v APK | nejvýš 4 |
