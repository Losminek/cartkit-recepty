# Vydání

Každý podadresář `r<N>/` je jedno vydání sady receptů: `manifest.json`, `manifest.sig`
a soubory uvedené v manifestu. Obsah je **bajt po bajtu shodný** s assety GitHub release `r<N>`
a commit s tímto adresářem je cílem tagu `r<N>`. Workflow `overit-vydani.yml` shodu kontroluje.

- Adresář vytváří `scripts/sestavit.sh` a podpis přidává `scripts/podepsat.sh`. Ručně se
  soubory neupravují: změna jediného bajtu rozbije hash nebo podpis.
- Publikované vydání se nemění ani nemaže. Oprava je nové vydání s vyšším číslem.
- `.gitattributes` vypíná převod konců řádků (`-text`), aby checkout na jakémkoli systému
  zachoval přesné bajty.
- První podepsané vydání je `r2` (sada v prvním APK má `sequence = 1`).

## Sestavení r2

Z kořene datového repa v prostředí JDK 21 a Android SDK s lokálně připravenou distribucí Gradlu a závislostmi spusť:

```bash
NAKUPY_DIR=/cesta/ke/klonu/CartKit scripts/sestavit.sh 2 keys/6a7c61c9d75ed506.pem
```

Skript vezme JSON z assets aplikace, doplní katalog a přidá PNG pro známá ID.
`ReleaseCli manifest --min-app 10002` zapíše manifest schématu 2. Výsledkem je nepodepsané
`vydani/r2/`. Výchozí `issuedAt` je pozdější ze dvou časů v UTC – času commitu HEAD
v `NAKUPY_DIR` a času posledního commitu tohoto repa, který změnil `loga/`.
Pro vlastní reprodukovatelný čas vydání nastav `SOURCE_DATE_EPOCH` na počet sekund od epochy.
Stejné vstupy včetně času dávají stejné bajty. Existující vydání skript odmítne.

CartKit 1.0.1 skončí při čtení hlavičky r2 s `NEWER_APP` a dál používá přibalenou sadu.

## Sestavení r3

Pro r3 použij recepty z větve `main` aplikace ve verzi CartKit 1.2.0 (commit `2e619f5`)
a loga s podložkami z tohoto repozitáře.

```bash
MIN_APP=10100 NAKUPY_DIR=/cesta/ke/klonu/CartKit scripts/sestavit.sh 3 keys/6a7c61c9d75ed506.pem
```

Recepty používají `emit.cover` pro obálky letáků (D45). Toto pole podporuje CartKit
od 1.1.0, proto `ReleaseCli` vyžaduje `minAppVersionCode` alespoň 10100 (`COVER_MIN_APP`).
Schéma manifestu zůstává 2. CartKit 1.0.2 s aktivní sadou r2 na ní zůstane
a CartKit 1.0.1 dál používá přibalenou sadu.
