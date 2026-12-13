# cartkit-recepty

Podepsaná sada **receptů letáků** pro **CartKit**, Android aplikaci pro věrnostní karty,
letáky a nákupní seznamy. Aplikace funguje offline a nemá
vlastní server ani účty. Odkaz na aplikaci: **TODO** (doplní se při prvním veřejném vydání).

Repo obsahuje jen data a nástroje k jejich vydání:

| Cesta | Obsah |
|---|---|
| `vydani/r<N>/` | vydané sady: `manifest.json`, `manifest.sig` a soubory katalogu, receptů, prodejen a log, bajt po bajtu shodné s assety vydání `r<N>` |
| `loga/` | připravená PNG řetězců a [uvedení zdrojů](loga/ATTRIBUTION.md) |
| `keys/` | veřejné klíče Ed25519, kterými se sady podepisují ([keys/README.md](keys/README.md)) |
| `schema/` | popis formátu manifestu, katalogu a receptu ([schema/README.md](schema/README.md)) |
| `scripts/` | skripty pro lokální sestavení, podpis a ověření vydání |
| `docs/podpis.md` | návod pro správce: klíč, vydání, rotace, revokace, kompromitace |
| `.github/workflows/` | ověření publikovaného vydání (bez tajemství, jen čtení) |

## Recepty jsou data, ne kód

Recept je JSON s pevnou, úzkou gramatikou (schéma verze 1). Popisuje, odkud si aplikace
v telefonu uživatele stáhne aktuální leták řetězce: URL na webu řetězce, pevně dané operace
interpretu (`get`, `capture`, `each`, `emit`…) a cesty v odpovědi. **Recept se nikdy nespouští
jako kód.** Neobsahuje JavaScript, výrazy, regulární výrazy autora ani reflexi. Interpret
v aplikaci zná jen pevnou sadu operací s limity velikosti, hloubky a počtu kroků. Hosty, na
které se smí recept obrátit, jsou napevno v kódu aplikace pro každý řetězec zvlášť. Podpis
sady tento allowlist ani limity nerozšiřuje.

## Jak aplikace sadu čte

Sady r2 a r3 používají stejné schéma 2. Sada r2 má `minAppVersionCode` 10002
(CartKit 1.0.2), r3 kvůli obálkám letáků vyžaduje 10100 (CartKit 1.1.0).
CartKit 1.0.2 s aktivní r2 na ní zůstane. CartKit 1.0.1 obě vydání odmítne už
v hlavičce jako `NEWER_APP` a dál používá přibalenou sadu.

1. Nejvýš jednou za 24 hodin stáhne
   `https://github.com/Losminek/cartkit-recepty/releases/latest/download/manifest.json`
   a `…/releases/latest/download/manifest.sig`.
2. Ověří podpis Ed25519 nad **přesnými bajty** `manifest.json` proti veřejným klíčům
   zabudovaným v APK, teprve potom manifest čte.
3. Porovná `sequence` s nejvyšším dosud přijatým vydáním. Starší nebo stejné vydání s jiným
   obsahem odmítne.
4. Stáhne soubory uvedené v manifestu z téhož vydání `r<sequence>` a každý ověří délkou
   a SHA-256. Pak zvaliduje celou sadu a atomicky ji aktivuje.
5. Při jakékoli chybě dál používá poslední přijatou sadu, případně sadu přibalenou v APK.

Allowlist hostingu je v aplikaci oddělený od allowlistu řetězců: `github.com`
a `release-assets.githubusercontent.com`, jen HTTPS, nejvýš 3 přesměrování.

## Důvěra stojí na podpisu, ne na hostingu

GitHub je pro aplikaci **nedůvěryhodný kanál**. Kdo by ovládl toto repo nebo účet, může vydání
zadržet nebo smazat, ale nepodvrhne sadu, kterou by aplikace přijala. K tomu je potřeba
privátní klíč, který je jen offline u správce. Klíč nemá žádný CI, GitHub Secrets ani agent.

- **Monotónní `sequence`.** Každé vydání má vyšší číslo než všechna předchozí. Číslo se nikdy
  nepoužije znovu. Aplikace si pamatuje nejvyšší přijaté číslo a odmítne návrat ke staršímu
  podepsanému vydání (rollback). Stejné číslo s jiným obsahem hlásí jako equivokaci.
- **Immutable releases `r<sequence>`.** Každé vydání je GitHub release s tagem `r<sequence>`.
  Assety se nahrají do draftu a release se publikuje jako immutable: tag ani soubory pak nejde
  změnit ani smazat a jméno tagu nejde znovu použít. Chyba se opravuje dalším vydáním.
- **Zastarání.** Hosting může nové vydání zamlčet. Aplikace proto ukazuje podepsané `issuedAt`
  a u sady starší než 60 dní zobrazí varování. Sada dál funguje.
- **Revokace a rotace klíčů** přicházejí jen novou verzí aplikace, nikdy přes toto repo.

První podepsané vydání je `r2`. Sada přibalená v prvním APK má `sequence = 1` a není podepsaná
(její integritu chrání podpis APK).

## Ochranné známky a obsah řetězců

Názvy obchodních řetězců v receptech a v `chains.json` slouží jen k označení, s jakým webem
recept pracuje. Ochranné známky patří jejich vlastníkům. Projekt s řetězci nespolupracuje
a nic nenaznačuje jejich souhlas. Ve vydání jsou loga pro identifikaci karet a výběr obchodu.
Pole `logo` v katalogu odkazuje na soubor ověřený manifestem. Na žádost vlastníka lze
logo odebrat dalším vydáním. Leták si stahuje aplikace v telefonu přímo z webu řetězce.
Zdroje a licence jednotlivých log uvádí [přehled log](loga/ATTRIBUTION.md).

## Ověření vydání

```bash
gh release download r<N> --repo Losminek/cartkit-recepty --dir /tmp/r<N>
scripts/overit.sh --sequence <N> /tmp/r<N>
```

Skript potřebuje `bash`, `openssl` 3.x, `jq`, `sha256sum` a Python 3.10+. Ověří podpis klíči z `keys/`,
tvar manifestu, úplnost, délky a SHA-256 všech souborů i odkazy, formát a rozměry log. Stejnou kontrolu dělá workflow
`.github/workflows/overit-vydani.yml` po publikaci každého vydání.

## Licence

Obsah repa je uvolněn pod **CC0 1.0 Universal** ([LICENSE](LICENSE), SPDX `CC0-1.0`).
CC0 se týká jen práv autora repa. **Nepokrývá loga, ochranné známky, názvy ani obsah webů
obchodních řetězců** (CC0 §4a a §4c), na které recepty odkazují. Ta zůstávají vlastníkům.

## Kontakt

Daniel Lošák, info@losak.cz. Problémy s podpisem, podezření na kompromitaci klíče nebo
zranitelnost hlaste soukromě podle [SECURITY.md](SECURITY.md), ne veřejným issue.

---

## English

**cartkit-recepty** holds the signed flyer *recipe* set for **CartKit**, an offline-first Android app for loyalty cards, store flyers and shopping lists.
App link: TODO.

- **Data only.** A recipe is JSON in a narrow grammar (schema version 1) that tells the app's
  fixed interpreter where to fetch a store's current flyer. Recipes are never executed as code:
  no JavaScript, no expressions, no author-supplied regexes. Allowed hosts and limits are
  hard-coded in the app and a signature never extends them.
- **How the app reads it.** Schema 2 adds logo files and requires `minAppVersionCode` ≥ 10002.
  Both r2 and r3 use schema 2. The minimum is 10002 for r2 and 10100 (CartKit 1.1.0) for r3
  because its recipes include flyer covers. CartKit 1.0.2 keeps an active r2. Version 1.0.1
  rejects both releases at the header and keeps its bundled recipes. At most once a day the app fetches
  `…/releases/latest/download/manifest.json` and `manifest.sig`, verifies the Ed25519
  signature over the exact manifest bytes against public keys built into the APK, then fetches
  the listed files from the same release `r<sequence>` and checks each length and SHA-256.
- **Trust comes from the signature, not from hosting.** The signing key is kept offline by the
  maintainer; CI never has it. `sequence` is strictly increasing and never reused (rollback
  protection). Every release is an immutable GitHub release tagged `r<sequence>`. Key rotation
  and revocation ship only with a new app version.
- **Trademarks.** Store names and logos belong to their owners. Logos identify the stores
  in the app. The project is independent of the stores. [Logo credits](loga/ATTRIBUTION.md)
- **Licence.** CC0-1.0 ([LICENSE](LICENSE)). It does not cover the logos, trademarks, names or website
  content of the stores the recipes refer to.
- **Contact.** Daniel Lošák, info@losak.cz. Report signing problems or a suspected key
  compromise privately, see [SECURITY.md](SECURITY.md).
