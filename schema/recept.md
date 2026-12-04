# Katalog a recepty (schemaVersion 1)

Recept je **deklarativní data** pro pevný interpret v aplikaci. Nejde o kód: neobsahuje
JavaScript, výrazy, volné regulární výrazy ani odkazy na funkce. Interpret zná jen operace
uvedené níže. Hosty, na které se smí recept obrátit, jsou v kódu aplikace pro každý řetězec
zvlášť. Recept je nerozšíří a podpis sady také ne.

Všechny soubory jsou JSON v UTF-8. Neznámé pole znamená odmítnutí celé sady.

## 1. Katalog `chains.json`

Pole přesně deseti objektů, jeden pro každý známý řetězec: `lidl`, `kaufland`, `penny`,
`albert`, `billa`, `tesco`, `globus`, `dm`, `rossmann`, `teta`. Žádný nesmí chybět ani se
opakovat.

| Pole | Typ | Povinné | Pravidlo |
|---|---|---|---|
| `chainId` | řetězec | ano | jedno z deseti ID výše |
| `webUrl` | řetězec | ano | HTTPS odkaz na stránku letáků na přesném hostu daného řetězce (napevno v aplikaci) |
| `logoUrl` | řetězec nebo `null` | ne | URL ikony na povoleném hostu. Allowlist log je zatím prázdný, takže hodnota musí být `null` |
| `recipe` | řetězec nebo `null` | ne | jméno souboru receptu ve vydání. Řetězce jen s webovým odkazem (`albert`, `tesco`, `dm`) recept mít nesmí |

## 2. Soubor receptu

Kořen je objekt s `"schemaVersion": 1` a jedním ze dvou tvarů.

**Samostatný recept** (např. `lidl.json`):

| Pole | Povinné | Význam |
|---|---|---|
| `schemaVersion` | ano | `1` |
| `chain` | ano | ID řetězce, musí odpovídat `chainId` v katalogu |
| `params` | ano | objekt `jméno → řetězec`, hodnoty konfigurace (např. URL) |
| `vars` | ne | pole jmen lokálních proměnných programu |
| `list` | ano | program fáze „seznam letáků“ |
| `pages` | ano | program fáze „stránky letáku“ |
| `items` | ano | program fáze „položky letáku“ |

**Recept nad šablonou** (např. `rossmann.json` nad `publitas.json`):

| Pole | Povinné | Význam |
|---|---|---|
| `schemaVersion`, `chain`, `params` | ano | jako výše |
| `template` | ano | jméno šablony bez `.json`. Šablona je soubor ve stejném vydání |
| `discover` | ne | kroky, které se provedou před programem `list` šablony. Nesmí obsahovat `emit` |

Šablona obsahuje jen `schemaVersion`, `vars`, `list`, `pages` a `items`, bez `chain`
a `params`. Validuje se vždy ve spojení s konkrétním řetězcem.

Jména (`params`, `vars`) mají tvar `[A-Za-z][A-Za-z0-9_]{0,31}`, nesmí se překrývat a nesmí
být vestavěná: `doc`, `index`, `variant`, `offset`, `pageNumber`, `dayFrom`, `dayTo`, `id`,
`detail`, `token`, `count`.

## 3. Program

Každá fáze je pole kroků `{"op": "<operace>", …}`. Poslední krok fáze je vždy `emit` a `emit`
nesmí být nikde jinde. Všechny fáze dohromady mají nejvýš 64 kroků.

| Operace | Pole (`?` = volitelné) | Význam |
|---|---|---|
| `get` | `url`, `format` | stáhne URL (jen HTTPS na povoleném hostu). `format` je `text` nebo `json`, výsledek je `doc` |
| `set` | `as`, `value` | uloží hodnotu do lokální proměnné |
| `each` | `as`, `path` | pro každý prvek pole na cestě |
| `where` | `value`, `equals` | pokračuje jen při shodě |
| `lookup` | `as`, `path`, `key` | najde prvek pole podle klíče |
| `capture` | `as`, `after`, `pattern`, `tag?` | v textu najde značku `after` (1–128 znaků) a vezme hodnotu podle vzoru. `pattern` je jen `[^"]+` nebo `[^<]+` |
| `dates` | `value` | z textu platnosti nastaví `dayFrom` a `dayTo` |
| `range` | `value` | projde stránky `1..value` (`pageNumber`), nejvýš 256 |
| `paginate` | `url`, `rows`, `total`, `as`, `groupBy?` | stránkované API. `groupBy` smí jen produktová dávka Globusu |
| `emit` v `list` | `id`, `name`, `from`, `to`, `region?`, `detail?`, `token?`, `count?` | jeden leták |
| `emit` v `pages` | `number`, právě jedno z `images` / `variants`, `text?` | jedna stránka. `images` je objekt `šířka → URL` (1–16 položek), `variants` je `{sizes, default, url}` |
| `emit` v `items` | `name`, `price?`, `fallbackPrice?`, `originalPrice?`, `unit?`, `rect?`, `scale?`, `page?` | jedna položka. `scale` je `"1"` nebo `"100"` |

- `as` musí být jméno z `vars`.
- Cesty (`path`, `rows`, `total`, `rect`, `groupBy`) mají tvar `jméno(.klíč)*`, nejvýš
  192 znaků, a začínají známým jménem.
- `tag` je `[a-z]{1,16}`.

## 4. Hodnoty a šablony hodnot

Řetězcové hodnoty mohou obsahovat zástupce `{jméno.cesta|režim}`. Jméno musí být parametr,
lokální proměnná nebo vestavěné jméno. Režim je volitelný: `query` (zakóduje do URL), `base`
(základ URL), `pad4`, `day`. Jiné složené závorky nejsou povolené.

V URL smí být nezakódovaný zástupce jen na začátku (celý základ URL, za ním `/`, `?` nebo
konec). Jinde musí mít režim `query`. Pevná část URL musí být HTTPS na hostu z allowlistu
daného řetězce, bez znaků `\ " < > # { } | ^` `` ` `` `[ ]` a s platným percent-encodingem.

## 5. Běhové limity interpretu

Odpověď zdroje nejvýš 2 MiB, nejvýš 3 přesměrování (každé znovu proti allowlistu), hloubka
JSON odpovědi 64, na jednu fázi nejvýš 128 požadavků a 32 MiB dat, nejvýš 8 192 řádků,
256 stránek, rozpočet skenování textu 64 Mi znaků. Překročení ukončí běh receptu chybou
limitu. Aplikace dál funguje a odkaz na web řetězce z katalogu zůstává k dispozici.
