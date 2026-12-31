# ADR 0012: genotypes take less space on iOS

**Date:** 2026-12-31 · **Status:** Accepted · **Amends:** [0010](0010-native-apps.md)

## Context

The iOS app ran the web's schema verbatim. Its `genotype` table repeats the person's 36-character id
in every row and again in the rsid index: about 80 MB per genome of 650,000 markers, so a family of
six shows as some 500 MB in the iPhone's storage list. Deleting a genome did not help, because
SQLite keeps freed pages in the file.

## Decision

- iOS keeps the rows in `genotype_row`, under a small integer key that `genotype_person` maps to the
  person's id. `genotype` is a view over the two with the web table's columns, so queries are
  unchanged; only the few statements that write genotypes know the difference. A genome takes about
  33 MB.
- A database from before is converted once, at launch. If that fails (a full disk) it is left as it
  was, the app works on it, and the next launch tries again.
- After a delete the file is rewritten (`VACUUM`) once more than 16 MB in it is unused.
- `SCHEMA_SQL` stays the web's text, compared by the test; everything but this table runs as it is.
  Backups carry genome files, not rows, so the format between the three apps does not change.

## Consequences

- A build from before this one cannot open a converted database: no going back to an older TestFlight
  build without reinstalling and restoring a backup.
- Converting needs free space for a second copy of the genotypes while it runs.
- Android and the web keep the wide table. The same change would fit them if space matters there.
