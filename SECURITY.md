# Bezpečnostní hlášení

Soukromý kontakt: info@losak.cz (Daniel Lošák).
Problém hlaste e-mailem, ne veřejným issue. Do veřejného issue nevkládejte tajemství,
osobní údaje ani podrobnosti dosud neopravené zranitelnosti.

Týká se zejména:

- vydání, které neprojde `scripts/overit.sh`, nebo podpisu, který nesedí na klíč v `keys/`;
- vydání, které jste nečekali (nové `r<N>` bez zjevného důvodu, změněné poznámky, chybějící
  vydání) a podezření, že někdo ovládl repo nebo podpisový klíč;
- receptu, který by aplikaci dovedl mimo povolené hosty nebo mimo limity interpretu.

Hlášení má obsahovat tag vydání, výstup `scripts/overit.sh`, verzi aplikace a stručný dopad.
Neprovádějte útoky proti webům obchodních řetězců ani proti cizím službám.

Při kompromitaci klíče postupuje správce podle [docs/podpis.md](docs/podpis.md) §6. Revokace
klíče se k uživatelům dostane jen novou verzí aplikace. Projekt zatím nestanovuje
garantovanou dobu reakce.

## English

Report security issues privately to info@losak.cz (Daniel Lošák), not in a public issue.
This covers releases that fail `scripts/overit.sh`, unexpected releases, a suspected compromise
of the repository or the signing key, and recipes that could lead the app outside its allowed
hosts or interpreter limits. Include the release tag and the output of `scripts/overit.sh`.
