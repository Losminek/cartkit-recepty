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
