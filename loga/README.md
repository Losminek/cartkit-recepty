# Loga obchodů

Loga řetězců pro dlaždice karet a kulaté avatary v aplikaci CartKit (rozhodnutí D44).
Dlaždice karty má poměr 1,586:1 (formát ID-1). Plochu vyplní barva obchodu nastavená v aplikaci
a na ni aplikace vykreslí logo. Aplikace loga nestahuje z webů obchodů, dostane je jako součást
podepsané sady dat z tohoto repa.

> **Ochranné známky a loga patří jejich vlastníkům, nejsou předmětem licence CC0 tohoto repa
> a slouží jen k identifikaci karty daného obchodu v aplikaci; na žádost vlastníka budou
> odstraněna.**

Zdrojová loga byla připravena ručně 2026-12-10. Při sestavení skript přidá do sady
soubor `logo-<chainId>.png` pro každý řetězec z katalogu, který zde má vlastní PNG.
Pole `logo` v katalogu na tento soubor odkazuje podle [schématu 2](../schema/README.md).

## Obsah

| Cesta | Obsah |
|---|---|
| `<id>.png` | široké logo připravené pro aplikaci, `id` odpovídá `chainId` řetězce v `chains.json` |
| `zdroj/<id>.svg\|png\|jpg` | původní soubor, ze kterého se logo vyrenderovalo, bajt po bajtu shodný se staženým |
| `zdroje.tsv` | odkud logo je, licence na Commons, barva dlaždice, rozměry, velikost a SHA-256 PNG |

Sloupce `zdroje.tsv`:

| Sloupec | Význam |
|---|---|
| `id`, `nazev` | identifikátor a název řetězce |
| `zdroj_url` | přímá adresa staženého souboru |
| `stranka_licence` | stránka souboru na Wikimedia Commons, nebo stránka webu řetězce, kde se logo používá |
| `licence_poznamka` | licenční šablony z Commons (např. `PD-textlogo`, `Trademark`), u webu „oficiální web řetězce“ |
| `barva_dlazdice` | barva pozadí dlaždice jako ARGB `0xFFRRGGBB` |
| `sirka`, `vyska`, `bajty`, `sha256` | vlastnosti souboru `<id>.png` |
| `poznamka` | výhrady (varianta loga, nízké rozlišení zdroje, chybějící logo) |
| `podlozka` | zaoblený podklad v PNG podle Danielova výběru pro r3 ze dne 2026-12-13. Prázdné pole ponechá původní logo, `bila` přidá bílou (#FFFFFF), `tmava` tmavě šedou (#202020). |

Řetězec bez řádku s PNG (prázdné `sirka` atd.) logo nemá. Aplikace pro něj použije zálohu podle
D20: barvu a iniciálu.

## Kontrastní podložky pro r3

CartKit 1.2 vykresluje logo přímo na barvu karty. Sloupec `barva_dlazdice` se ve schématu 2
do katalogu nepřenáší, takže například červený nápis Rossmann splýval s červenou kartou.
Podložka je součástí PNG a funguje i ve vydané aplikaci. Bílou dostalo 13 log, tmavou COOP,
OBI a MOL. BILLA, Globus a dalších 21 log má původní PNG.

Pro opakovanou přípravu vezmi PNG bez podložek z `vydani/r2/logo-<id>.png`, v pracovním
adresáři je pojmenuj `<id>.png` a spusť
`python3 -I scripts/loga.py VYSTUP --pripravit-png ORIGINALY --tabulka loga/zdroje.tsv`.
Ve verzi 1.3 převezme volbu barvy dlaždice pole `tileColor`. Při přechodu se pro těchto 16 log
obnoví PNG bez podložek a aktualizují se jejich údaje v TSV.

## Licence a výhrady

- **Ochranná známka platí vždy.** `PD-textlogo` nebo `PD-shape` na Commons znamená jen to, že logo
  nedosahuje prahu autorského díla. Ochrana známkou trvá. Loga se tu používají jen k identifikaci
  karty daného obchodu, nikdy jako vlastní značka aplikace ani ve screenshotech a propagaci
  (tam jen smyšlené obchody).
- **Soubory s CC BY-SA 4.0 na Commons** (Notino, Sportisimo, MAKRO) jsou sporné. Licence se týká
  souboru, který na Commons nahrál uživatel nebo zástupce firmy, logo samo je ochranná známka.
  Notino nahrálo logo se svolením firmy (VRT ticket). U MAKRO není autor uveden. Pokud se loga mají
  dostat do veřejné sady pod CC0, doporučuje se buď uvést autora a licenci u souboru, nebo použít
  jiný zdroj.
- **Upravená loga.** BILLA je přebarvená na bílou podle oficiální ikony webu (bílé BILLA na žluté).
  U Notina je odříznutý slogan. U COOP a Sportisimo je odstraněné bílé pozadí rastrového zdroje.
  U původních PNG z r2 spočívala úprava ostatních log v ořezu a zmenšení.
- **Loga z webů řetězců** (`licence_poznamka` „oficiální web řetězce“) jsou stažená jednorázově
  a ručně, jedním požadavkem na soubor, s obecným User-Agentem. Žádná ochrana (Cloudflare, captcha)
  se neobcházela. Kde web automat odmítl, logo se bralo z Commons, nebo zůstalo nenalezené.

## Postup přípravy (pro doplnění dalších log)

1. **Zdroj** v tomto pořadí:
   1. Wikimedia Commons, SVG: API `commons.wikimedia.org/w/api.php`, obecný User-Agent bez kontaktu
      (`CartKit-logo-prep/1.0`), sekvenčně. Zapsat stránku souboru a licenční šablonu z wikitextu.
      `upload.wikimedia.org` takové klienty omezuje (HTTP 429 s `Retry-After` až 600 s), proto
      je potřeba stahovat pomalu a hlavičku `Retry-After` respektovat.
   2. Oficiální web řetězce: SVG nebo PNG logo z hlavičky stránky, jen pokud jde stáhnout bez obcházení
      ochran.
   3. Jinak „nenalezeno“.
   Pozor na záměny: Globus (hypermarkety SB-Warenhaus, ne švýcarský Globus), Mountfield (zahradní
   technika, ne hokejový klub), Albert (logo řetězce, ne aplikace), JIP (JIP východočeská a.s., ne
   papírna na `jip.cz`), MAKRO (evropská varianta žlutá na modré, ne latinskoamerická červená).
2. **Render.** SVG se renderuje v headless Chromiu (`chrome-headless-shell` z Playwrightu),
   protože ImageMagick u SVG často chybuje. Stránka obsahuje jen `<img>` se zdrojovým SVG
   ve výšce 1400 px. Okno má 3700×1500 px, pozadí je průhledné
   (`--default-background-color=00000000`) a výstupem je `--screenshot`. Rastrové zdroje se načtou
   přímo.
3. **Úprava (Pillow).**
   - Ořez na neprůhledný obsah (alfa > 8).
   - Zmenšení filtrem Lanczos na výšku 176 px, plátno 192 px s okrajem 8 px. Šířka plyne
     z poměru, nejvýš 768 px. Širší logo se zmenší na šířku 752 px a na plátně 192 px se svisle
     vycentruje.
   - Logo, které je samo obdélníkem s vlastním pozadím (Lidl, PENNY, MAKRO, IKEA, Deichmann,
     ORLEN, Tchibo, Dráčik, Super zoo), zůstává tak, jak je.
   - JPEG nebo PNG s bílým pozadím:
     - Pokud logo obsahuje záměrně bílé části, odstraní se jen bílá spojená s okrajem a okraj
       se převede color-to-alpha (COOP).
     - Jinak se color-to-alpha převedou všechny světlé pixely (Sportisimo).
4. **Uložení.** PNG RGBA s `optimize`. Nad 64 KiB se kvantizuje na 256 barev (FASTOCTREE).
5. **Barva dlaždice.**
   - Barevný wordmark dostane bílou `0xFFFFFFFF`.
   - Bílý nebo světlý wordmark dostane tmavou značkovou barvu.
   - Logo s vlastním obdélníkem dostane barvu odečtenou z pixelů toho obdélníku, aby s dlaždicí
     splynulo.
6. **Kontrola.**
   - Každé PNG se prohlédne na kontaktním archu.
   - Prohlédne se i koláž všech dlaždic v poměru 1,586:1.
   - Do `zdroje.tsv` se doplní rozměry, velikost a SHA-256.
