# Podpis a vydání sady receptů

Návod pro správce (Daniel). Popisuje klíč Ed25519, vydání krok za krokem, rotaci, revokaci
a postup při kompromitaci. Vychází z rozhodnutí D15 (podepsaná sada) a D21 (hosting) projektu
CartKit a z postupu vydání NetKitu (lokální podpis, draft, publikace, immutable releases).

## 1. Role a hranice

| Kdo | Co dělá | Co nesmí |
|---|---|---|
| Správce | generuje klíč, podepisuje lokálně, nahrává draft, publikuje | dát privátní klíč do repa, cloudu, CI nebo agentovi |
| Agent (Claude, Codex) | píše recepty, skripty a dokumentaci, ověřuje veřejným klíčem | mít přístup k privátnímu klíči, podepisovat, publikovat |
| GitHub Actions | po publikaci ověří podpis a hashe (`overit-vydani.yml`) | mít klíč nebo jakékoli tajemství |

Důvěra aplikace stojí na veřejných klíčích zabudovaných v APK. Repo ani GitHub nejsou zdrojem
důvěry, jen distribučním kanálem.

## 2. Immutable releases (jednorázově, před prvním vydáním)

Ověřeno v oficiální dokumentaci GitHubu **2026-12-04**:

- [Preventing changes to your releases](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/preventing-changes-to-your-releases)
- [REST API: Repositories, immutable releases](https://docs.github.com/en/rest/repos/repos#enable-immutable-releases)
- [Immutable releases (koncept)](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases)

**UI:** hlavní stránka repa → **Settings** → sjet do sekce **Releases** → zaškrtnout
**Enable release immutability**.

**REST API** (vyžaduje admin přístup k repu):

```bash
# zapnout: odpověď 204 bez těla (409 Conflict při konfliktu)
gh api -X PUT repos/Losminek/cartkit-recepty/immutable-releases
# zkontrolovat: 200 a {"enabled": true, "enforced_by_owner": false}; 404 = vypnuto
gh api repos/Losminek/cartkit-recepty/immutable-releases
# vypnout (nepoužívat): DELETE, odpověď 204
```

Co platí podle dokumentace:

- Immutability se týká **jen budoucích vydání**. Proto ji zapni dřív, než publikuješ `r2`.
- Po publikaci je tag zamčený na commit a assety nejde změnit ani smazat. Název, poznámky
  a příznak latest/prerelease jdou upravit dál.
- Release jde smazat, ale jméno tagu už nikdy nepůjde použít znovu, ani v novém repu
  stejného jména.
- Doporučený postup je draft → nahrát všechny assety → publikovat.
- Publikace vytvoří release attestation (tag, SHA commitu, assety). Ověření:
  `gh release verify r<N>` a `gh release verify-asset r<N> <soubor>`
  ([manuál gh](https://cli.github.com/manual/gh_release_verify-asset)). Lokální `gh` 2.45.0
  tyto příkazy nemá, je potřeba novější verze (minimální verzi jsem neověřil).
- Release objekt v REST API má pole `immutable` (boolean). Workflow `overit-vydani.yml`
  selže, pokud publikované vydání immutable není.

## 3. Klíč Ed25519 (jednorázově)

### 3.1 Kde klíč leží

Privátní klíč je **jen offline**: šifrované USB (LUKS nebo VeraCrypt), připojené jen po dobu
podpisu, a druhá kopie na jiném šifrovaném médiu uložená jinde. Nikdy ne v git repozitáři,
synchronizované složce (Nextcloud, Drive), správci hesel s cloudem, GitHub Secrets ani na NAS
se vzdáleným přístupem.

Varianty a trade-offy:

| Varianta | Pro | Proti |
|---|---|---|
| **A. Klíč šifrovaný heslem na šifrovaném médiu** (výchozí `novy-klic.sh`) | dvě nezávislé vrstvy, ukradené médium samo nestačí | heslo se zadává při každém podpisu; zapomenuté heslo = ztracený klíč |
| B. Nešifrovaný klíč na šifrovaném médiu (`--bez-hesla`) | jednodušší podpis | ochranu nese jen šifrování média; při připojeném médiu je klíč čitelný pro každý proces uživatele |
| C. Hardwarový token | klíč nejde zkopírovat | Ed25519 přes PKCS#11 a `openssl pkeyutl -rawin` jsem neověřil, nová závislost; zvážit později |

Ztráta klíče bez kompromitace není katastrofa, ale nová vydání pak jdou jen s novým klíčem
v nové verzi APK (§5). Proto dvě kopie.

### 3.2 Vygenerování

Potřebuješ `openssl` 3.x (kvůli `pkeyutl -rawin`), `jq`, `sha256sum`. Připoj šifrované médium
a v klonu tohoto repa spusť:

```bash
scripts/novy-klic.sh /media/$USER/<médium>/cartkit-recepty/recepty-2026.pem
```

Skript:

1. odmítne cílový adresář uvnitř jakéhokoli git repozitáře a nepřepíše existující soubor;
2. s `umask 077` vygeneruje klíč (`openssl genpkey -algorithm ed25519`) a zašifruje ho heslem
   (`openssl pkcs8 -topk8 -scrypt`). Heslo si dvakrát vyžádá openssl, pak ještě jednou
   kvůli odvození veřejného klíče. Nešifrovaný klíč existuje jen v rouře mezi procesy;
3. uloží veřejný klíč do `keys/<keyId>.pem` a vypíše `keyId` a 32 B klíče v hex.
   Privátní klíč nikdy nevypisuje.

Ruční ekvivalent (stejný výsledek):

```bash
umask 077
openssl genpkey -algorithm ed25519 | openssl pkcs8 -topk8 -scrypt -out "$OFFLINE/recepty-2026.pem"
openssl pkey -in "$OFFLINE/recepty-2026.pem" -pubout -out /tmp/recepty.pub.pem
openssl pkey -pubin -in /tmp/recepty.pub.pem -outform DER | tail -c 32 | sha256sum | cut -c1-16   # keyId
```

### 3.3 Po vygenerování

1. Zkopíruj soubor s privátním klíčem na druhé offline médium. Ověř práva `0600`.
2. Volitelná kontrola nástrojem aplikace (z klonu vývojového repa):
   `./gradlew :shared:jvmRun --args="pubkey /cesta/k/keys/<keyId>.pem"` vypíše hex a `keyId`.
   Musí sedět s výstupem skriptu.
3. Doplň řádek do tabulky v [keys/README.md](../keys/README.md) a commitni `keys/<keyId>.pem`.
4. Předej `keyId` a hex klíče do vývojového repa: seznam důvěryhodných klíčů v APK (zadání 06).
   **Podepsané vydání má smysl až ve chvíli, kdy uživatelé mají APK s tímto klíčem.**

## 4. Vydání krok za krokem

Předpoklady: recept je změněný a commitnutý ve vývojovém repu, prošly JVM testy proti fixtures
a smoke proti živým webům, immutable releases jsou zapnuté (§2), klíč je v APK (§3.3).
Prostředí pro Gradle (JDK 21, SDK) podle `docs/toolchain.md` vývojového repa. Skripty
volají Gradle s `--offline`, nic nestahují.

```bash
export NAKUPY_DIR=/cesta/ke/klonu/CartKit       # kořen vývojového repa (main, čistý)
N=2                                             # poslední vydání + 1, první podepsané je 2
KEY=keys/<keyId>.pem
```

1. **Sestavit** nepodepsané vydání:

   ```bash
   scripts/sestavit.sh "$N" "$KEY"
   ```

   Zkopíruje recepty z `shared/src/androidMain/assets/flyer/recipes/` (bez manifestu)
   do `vydani/r$N/` a `ReleaseCli manifest` vytvoří deterministický `manifest.json`
   schématu 2 s `minAppVersionCode = 10002` a logy z `loga/`. Čas `issuedAt`
   určuje pozdější z časů commitu HEAD vývojového repa a posledního commitu měnícího `loga/`
   v tomto repu. Přednost má `SOURCE_DATE_EPOCH`. Skript odmítne necommitnuté změny v receptech
   či v `loga/` i číslo `N` nižší nebo rovné APK nebo existujícímu vydání. Vypíše commit
   vývojového repa, který patří do poznámek k vydání.
2. **Zkontrolovat obsah** proti předchozímu vydání: `diff -r vydani/r$((N-1)) vydani/r$N`
   (u prvního vydání proti assets v APK). Podepisuješ jen to, co jsi viděl.
3. **Podepsat** (připojit médium, po podpisu odpojit):

   ```bash
   scripts/podepsat.sh "vydani/r$N" /media/$USER/<médium>/cartkit-recepty/recepty-2026.pem
   ```

   Skript odmítne klíč v git repu nebo s právy pro skupinu či ostatní, ukáže `sequence`,
   `issuedAt`, `keyId` a soubory a čeká na potvrzení. Podepíše
   `openssl pkeyutl -sign -rawin` a hned spustí `scripts/overit.sh`. S nastaveným `NAKUPY_DIR`
   proběhne i `ReleaseCli verify`, tedy plná validace kódem aplikace. Když ověření selže,
   podpis smaže.
4. **Ověřit** ještě jednou samostatně: `scripts/overit.sh --sequence "$N" "vydani/r$N"`.
5. **Commit a push** adresáře `vydani/r$N` do `main` (zpráva např. `vydání r2: <co se změnilo>`).
   Tag bude ukazovat na tento commit.
6. **Draft release** se všemi assety:

   ```bash
   gh release create "r$N" --repo Losminek/cartkit-recepty --draft \
     --target "$(git rev-parse HEAD)" --title "Recepty r$N" \
     --notes "Zdroj: vývojové repo @<commit ze sestavit.sh>. Změny: …" \
     "vydani/r$N"/*
   ```

   Draft nemá tag, ten vznikne až publikací na zadaném commitu. Assety se jmenují podle
   souborů (`manifest.json`, `chains.json`…).
7. **Zkontrolovat draft:** stáhnout ho a porovnat.

   ```bash
   tmp=$(mktemp -d)
   gh release download "r$N" --repo Losminek/cartkit-recepty --dir "$tmp"
   scripts/overit.sh --sequence "$N" "$tmp" && diff -r "vydani/r$N" "$tmp"
   ```

8. **Publikovat** (tím se release uzamkne):

   ```bash
   gh release edit "r$N" --repo Losminek/cartkit-recepty --draft=false --latest
   ```

9. **Po publikaci:** workflow `Ověření vydání` musí skončit zeleně
   (`gh run list --repo Losminek/cartkit-recepty --workflow overit-vydani.yml`). Kontrola
   odkazu, který čte aplikace:
   `curl -fsSL https://github.com/Losminek/cartkit-recepty/releases/latest/download/manifest.json | jq .sequence`.
   S novějším `gh` navíc `gh release verify r$N`.
10. **Při dalším vydání APK** zachovej podle D44 samostatnou přibalenou sadu bez log
    (`sequence = 1`, `keyId = "apk"`).

### Když se něco pokazí

- **Chyba před publikací** (špatný soubor, překlep v poznámkách): draft smaž
  (`gh release delete r$N --yes`) a sestav vydání znovu s **novým číslem** `N+1`. Číslo, které
  už bylo podepsané, se nepoužívá znovu: pokud by podepsaný manifest unikl (push do gitu),
  druhý manifest se stejným číslem by aplikace hlásila jako equivokaci.
- **Chyba po publikaci:** vydání nejde změnit. Vydej `N+1` s opravou. Návrat ke staršímu
  obsahu je také nové vydání s vyšším číslem.
- **Vydání není latest** (např. publikováno v jiném pořadí): `gh release edit r$N --latest`.
  Aplikace čte jen `releases/latest`.

## 5. Rotace klíče (plánovaná)

Rotace jde **jen vydáním APK**. Repo ani podepsaná sada nové klíče nepřidávají.

1. Vygeneruj nový klíč (§3.2), přidej `keys/<nové-keyId>.pem` a řádek do `keys/README.md`.
2. Vydej APK, které věří **starému i novému** klíči (nejvýš 4 klíče, `TRUSTED_KEYS`).
3. Počkej, až se nové APK rozšíří. Do té doby podepisuj starým klíčem, protože starší
   instalace nový klíč neznají.
4. Přepni podepisování na nový klíč. Další APK může starý klíč vyřadit.
5. Starý privátní klíč zničit, nebo archivovat offline. Ve `keys/README.md` stav „vyřazen“.

## 6. Revokace a kompromitace

**Revokace** = ID klíče v seznamu revokovaných v APK. Aplikace pak podpis tímto klíčem odmítne
(`REVOKED`). Přesun `keys/<keyId>.pem` do `keys/revokovane/` jen zajistí, že `overit.sh`
a workflow tento podpis také odmítnou. Uživatelům se revokace dostane až s novým APK.

**Podezření na kompromitaci** (ztracené médium s nešifrovaným klíčem, únik hesla i média,
neočekávané vydání se správným podpisem):

1. Nic dalšího starým klíčem nepodepisuj.
2. Zkontroluj releases repa. Neočekávané vydání **smaž** (`gh release delete r<N> --yes`), ať
   nové instalace nedostanou podvrženou sadu jako latest. Imutabilita smazání nebrání, jen
   zabrání znovupoužití tagu.
3. Zkontroluj účet GitHub (přihlášení, tokeny, SSH klíče, deploy keys, collaborators,
   pravidla repa) a změň přístupy, pokud mohl útočník repo ovládat.
4. Vygeneruj nový klíč (§3.2) a vydej APK, které věří novému klíči a staré `keyId` má
   v seznamu revokovaných. Starý veřejný klíč přesuň do `keys/revokovane/`.
5. Nové vydání podepiš novým klíčem s `sequence` vyšší než **jakékoli** vydání, které mohl
   útočník podepsat (aplikace si pamatuje nejvyšší přijaté číslo).
6. Informuj uživatele (README, poznámky k vydání APK) a zapiš incident do dokumentace
   vývojového repa.

Zbytkové riziko: útočník s klíčem a s možností doručit sadu (repo nebo zrcadlo) může podepsat
vydání s obrovským `sequence`. Instalace, které ho přijmou, pak legitimní vydání s nižším
číslem odmítnou jako `OLDER`, a to i po revokaci klíče. Ochrana proti tomu je otevřená
otázka pro aplikaci (např. omezení skoku `sequence` nebo reset hranice při revokaci klíče).
Bez klíče nemůže útočník s přístupem k repu podvrhnout nic. Může jen vydání zadržet
(aplikace po 60 dnech varuje) nebo smazat.

## 7. Nikdy

- Privátní klíč do repa, CI, GitHub Secrets, cloudu nebo agentovi. Nikdy ho nevypisovat.
- Podepsat soubory, které jsi neprošel (§4 krok 2).
- Znovu použít podepsané `sequence`.
- Publikovat bez draftu nebo před nahráním všech assetů.
- Upravit soubory ve `vydani/` ručně.
