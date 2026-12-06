# Veřejné klíče

Sem patří **jen veřejné klíče** Ed25519, kterými správce podepisuje `manifest.json` vydání.
**Privátní klíč sem nikdy nepatří**, ani šifrovaný. Leží offline mimo jakýkoli git repozitář
(viz [docs/podpis.md](../docs/podpis.md)). `scripts/overit.sh` odmítne v tomto adresáři
cokoli, co není veřejný klíč Ed25519 v níže popsaném tvaru.

Klíče v tomto adresáři **nejsou zdrojem důvěry aplikace**. Aplikace věří jen klíčům
zabudovaným v APK. Adresář slouží k ručnímu a automatickému ověření vydání (`scripts/overit.sh`,
workflow) a jako veřejný záznam, které klíče existují.

## Formát souboru

- Jméno: `<keyId>.pem`, kde `keyId` je prvních 8 bajtů SHA-256 nad 32 bajty surového
  veřejného klíče zapsaných jako 16 malých hex znaků. Stejná hodnota je v poli `keyId`
  manifestu.
- Obsah: SubjectPublicKeyInfo podle RFC 8410 v PEM, přesně tři řádky s koncem LF:

  ```text
  -----BEGIN PUBLIC KEY-----
  MCowBQYDK2VwAyEA<zbytek base64, celkem 60 znaků>
  -----END PUBLIC KEY-----
  ```

  DER má 44 bajtů: pevná hlavička `302a300506032b6570032100` (OID id-Ed25519 podle RFC 8410)
  a 32 bajtů klíče. Tento tvar vytváří `openssl pkey -pubout` a čte ho `ReleaseCli pubkey`.
- Ruční výpočet `keyId`:

  ```bash
  openssl pkey -pubin -in keys/<keyId>.pem -outform DER | tail -c 32 | sha256sum | cut -c1-16
  ```

- Revokovaný klíč se přesune do `keys/revokovane/<keyId>.pem`. Revokace v aplikaci platí až
  od verze APK, která ho má v seznamu revokovaných ID. Přesun zde jen zajistí, že
  `scripts/overit.sh` a workflow podpis tímto klíčem odmítnou.

## Evidence klíčů

| keyId | Vytvořen | Stav | V APK od verze | Poznámka |
|---|---|---|---|---|
| `6a7c61c9d75ed506` | 2026-12-06 | aktivní | 1.0.0 | První klíč. Privátní klíč je u správce, šifrovaný heslem (scrypt). |
