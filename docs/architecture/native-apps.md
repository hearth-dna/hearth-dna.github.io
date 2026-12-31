# Native apps

How the Compose (Android) and SwiftUI (iOS) apps are put together, and what each screen must do.
The decision and its staging are [ADR 0010](../decisions/0010-native-apps.md). The web app remains
the reference for behaviour: when this page and `frontend/` disagree, `frontend/` is right and this
page is out of date.

## Layers (the same on both platforms)

| Layer | Android (`mobile/android/app/src/main/kotlin/com/hearth/`) | iOS (`mobile/ios/Hearth/Native/`) |
| --- | --- | --- |
| Database | `data/Db.kt`: framework `SQLiteOpenHelper`, `user.db` in app-private storage | `Data/Db.swift`: `libsqlite3`, `user.db` in Application Support, excluded from iCloud backup |
| Schema | `data/Schema.kt`: `SCHEMA_SQL` copied verbatim from `frontend/src/db/schema.ts`; a unit test compares them | `Data/Schema.swift`, same test; genotypes are stored in smaller tables behind a view (ADR 0012) |
| SQL seam | `data/Sql.kt`: the interface `Db` implements on the phone and a JDBC SQLite implements in JVM tests | — (tests use an in-memory `Db`) |
| Repository | `data/Repo.kt`: people, pedigree, genotypes, health log, attachments, consents, sharing log, meta; every write that changes rows bumps `meta.generation` | `Data/Repo.swift` |
| Files beside the database | `data/Blobs.kt`: genome originals (`genome-<sha>.gz`), rebuilt genomes, attachments (`att-<sha>.bin`) | `Data/Blobs.swift` |
| Pure logic | `genome/`, `kb/`, `family/`, `ask/`, `health/`, `charts/`, `documents/`, `attachments/`, `export/`: one file per `frontend/src` module, each tested like it | the same groups, capitalised |
| Backups | `backup/`: dump v2 read and write, v1 read, restore, `Dir` places (SAF, Drive, Dropbox), the scheduler | `Backup/` (plus iCloud) |
| Network | `Egress.kt`, the only file that opens a connection (`EgressTest`) | `Egress.swift` (`EgressTests`) |
| Strings | `i18n/Strings.kt`: the web JSON from assets, a language chosen in Settings | `I18n/Strings.swift` |
| Screens | `ui/…` Compose + Material 3; `MainActivity` | `UI/…` SwiftUI |

## Screens

Five tabs, the web's top-level pages that fit a phone's bar, in the web's order (App.tsx):
**People**, **Health**, **DNA**, **Ask**, **Settings**. The web's other pages (Lookup, Import, Charts,
under "More" there) are not tabs here: Lookup opens from a marker on the DNA tab; Import's parts live
in People (genome files) and Health (documents); Charts open over the Health tab (see "Charts" below).

- **People** (PeoplePage.tsx): cards, table or pedigree tree; add and edit a person; parent links;
  import a DNA file for one person or several at once, behind the `import_genome` consent (and
  `import_minor` with the guardian statement for someone under 18). A person's **report**
  (PersonPage.tsx) shows their files, the Mendelian check against each parent and the trio, a way
  into their health log, and the knowledge-base findings, sortable.
- **DNA** (DnaPage.tsx): every marker the knowledge base describes, most clinically useful first
  (`Viewer.rankEntries`: evidence grade, medical before lifestyle, impact), with each person's
  genotype under it. Filter by person, area of medicine (`kb.areas`, named in the app's language),
  text and notability; tick markers to send only those. What is shown becomes a context pack
  (question optional, pseudonymised unless real names are switched on) previewed exactly as it
  leaves, with the same copy, share and open-in-an-assistant actions as Ask. Each marker opens the
  **family lookup**.
- **Lookup** (FamilyPage.tsx, opened from DNA): search the kb by gene, drug, condition or rsid;
  every person's genotype at it, and who inherited which allele (the pedigree with the allele on each
  line, risk alleles marked, ambiguous lines dashed, impossible ones red).
- **Health**: the log below, plus a quick measurement row and a quick symptom row (a symptom or
  a procedure such as teeth cleaning, an optional 1–10 rating for a symptom and an optional note; of
  the structured details only the teeth of a dental entry, on the tooth chart, see below),
  both folded to their label until tapped; the quick symptom row takes an illness too (a cold, "feeling unwell") and a medicine (listed by ingredient; a brand name finds its ingredient). Its box searches the lists as you type, by any name, like the web's `PresetSearch`: a preset found by another name than the one shown says which beside it. On iOS
  what is **still going on** (`Health/Recovery.swift`, the web's `health/recovery.ts`) is listed above
  them, an illness with its symptoms, each with a Recovered button that saves the recovery as of now;
  the add form offers the same list, and a recovery's card says how many days it lasted. Android
  adds a recovery through the form only, and neither phone draws it on the severity chart yet;
  the log as cards, a table, or the **body map** over
  cards (BodyMap.tsx: the same figures, male or female and by age group, read from
  `mobile/body-figures.json`, which `mobileFigures.test.ts` keeps equal to what the web draws; a tap
  zooms in on a part and filters to it and its side, the mouth shows the teeth); attachments (kept in the app, viewed in
  the app, never handed to another app) and **Read a document** with the user's own Gemini key
  (key in the Keystore / Keychain, the `read_document_byok` consent, a confirmation per send, a
  sharing-log row with metadata only; the reply is a draft for the add form). A saved entry opens
  with **Edit**: the add form filled in, person and type fixed, for another date, time or any other
  field; what the phone does not show (a lab reading's range, the web's other details) is kept.
  Entries are ticked for Ask AI; a long press on a tick is the web's shift-click (everything from
  the last one ticked to that one follows it), and the selection row ticks all that are shown and puts a
  label (a tag) on the ticked entries or takes it off.
- **Ask** (AskPage.tsx): the question classified on the phone, suggested records with reasons,
  search for more, the context pack previewed exactly as sent (character for character the web's),
  then **copy** it, hand it to the **system share sheet**, or **open it in an assistant** (`Assistants`,
  the web's list: ChatGPT, Claude, Gemini, Google AI Mode, Mistral, Perplexity, Copilot, Grok,
  DeepSeek) with the text already typed in; where the assistant takes no message in its address, or
  the pack is over 8 000 characters, it is copied and the assistant's page opened to paste it into.
  **Ask AI from any screen**, as on the web: the top bars of People, a person's report, Health, DNA
  and Settings (and the lookup on Android, where it is a screen, not a sheet) carry an Ask AI
  button with a count. Health-log entries are ticked on their cards and table rows, DNA markers
  with their own ticks, and opening Ask, by the button or the tab, takes them into the pack; Charts
  has a button that takes the readings drawn. The question and the pack live in `AskBasket`, in
  memory only. On Android only the open screen's ticks count, as on the web; on iOS every tab stays
  alive, so ticks on any of them count, and Ask reads the records again each time it appears.
  Opened by the button, Ask has a Back button (and Android's system Back) to the tab it was pressed
  on, which is left as it was: a person's report or the lookup is still open. Opened from the tab
  bar it has none.
  Copy, share and each assistant act on one tap, with no dialog before or after: the result is said
  in the row (iOS) or a snackbar (Android), and each is logged in the sharing log and the chat
  history. Opening an assistant copies the pack too, since the assistant's own app may open and
  drop the prefilled text. The address is handed to the system browser; the app opens no connection
  of its own, so it does not pass through `Egress`.
- **Settings** (SettingsPage.tsx): language; full dump export and import (several files at once, see
  below); the backup place; open formats (CSV, JSON Lines); the Gemini key; consents with revoke
  (revoking deletes what the consent covered); the sharing log; erase everything; **check the
  database** (`PRAGMA quick_check`); and, under About, the version and build number of the app and
  the link to the source code (AGPL-3.0), whose address comes from `HEARTH_SOURCE_URL` at build
  time. A sync status sits in the top bars.

### A damaged database

The web's repair path (`Database.repair`, RepairScreen.tsx), on both phones. A database file that
turns out damaged (`SQLITE_CORRUPT`, `SQLITE_NOTADB`), at start-up or during use, puts a repair
screen in place of the app. Android's default handler would delete such a file; `Db.kt` replaces it
with one that keeps the file. Repair reads every table but genotypes, keeping the rows before a bad
page (`salvage`), starts a clean database, puts the rows back by column name with foreign keys off
(`restoreSalvage`), then rebuilds each person's genotypes from the genome files kept beside the
database (`rebuildGenomesFromCache`: the original named by the latest `source_file`, else the rebuilt
`generic-<person>-<rows>.gz`). Anything still missing comes back from a backup.

### Space on the iPhone

Everything lives on the phone; the backup place holds copies. A genome takes about 33 MB of database
(ADR 0012) plus its gzipped original (about 6 MB). A database from before ADR 0012 is converted at
launch, off the main thread, behind a progress view. `Repo.pruneBlobs`, which follows every delete,
also rewrites the file (`Db.reclaimSpace`) once more than 16 MB in it is unused.

### Backups

The web's rules (`frontend/src/backup/scheduler.ts`, `docs/architecture/storage/backup-folder.md`):
the snapshot after every change (debounced 5 s), newer data in the place loaded first (at start,
on returning to the foreground, before every backup), genomes and sealed document copies beside a
folder snapshot, rotations where the place does not version files itself. Places: a folder or a
single file from the system picker, Google Drive or Dropbox (ADR 0009), and iCloud Drive on iOS.
The passphrase is kept in the Keystore / Keychain under the name the web shell used.

**Restoring picks several files at once** (`loadFiles` / `Loader.load`, scheduler.ts `loadFiles`),
because a phone's picker selects within one folder and a folder backup keeps its genomes in a
subfolder: a backup file, its genome files, or a zip of the whole folder, told apart by content. A
snapshot that arrives without its genomes remembers who still needs one (`meta`
`genomes-elsewhere`), and Settings offers "Load DNA files…" until they are picked; a genome file is
recognised by its bytes, or by the text inside (a drive may hand a `.gz` over decompressed). A backup
whose zip lacks a genome, or whose genome fails its hash, restores around the gap and names the
person (the web's rule, `missing-genome.hearth` in the fixtures). The web's "single-file copy for a
phone" is an ordinary dump v2 with the genomes inside, so one pick loads it.

## Formats the native code must match exactly

- **Schema**: `frontend/src/db/schema.ts`. Ids are random UUIDs (`crypto.randomUUID()` form),
  timestamps ISO 8601 UTC with milliseconds (`2026-09-21T10:00:00.000Z`), dates `YYYY-MM-DD`,
  times `HH:MM` or `''`. Health log `tags` is `formatTags(parseTags(text))`: lower-case, trimmed,
  de-duplicated, joined with `', '`.
- **Dump v2** (`docs/architecture/storage/dump-v2.md`, `frontend/src/export/container.ts`):
  - A plain file is a zip holding `header.json`, `manifest.json` and `journal.json`, plus genome
    entries.
  - An encrypted file is `HRTH2`, then a 2-byte big-endian header length, the plaintext header
    JSON, a 16-byte salt, a 12-byte nonce, and AES-256-GCM ciphertext of the zip (16-byte tag at
    the end). The key is PBKDF2-HMAC-SHA256 with 600 000 iterations.
  - The header needs `format == "hearth-dump"` and `version == 2`.
- **Journal rows** are raw SQL rows (snake_case columns), with two exceptions written in
  camelCase: `relationships` (`{parentId, childId}`) and `consents`
  (`{kind, version, subject, grantedAt}`; a row with `revokedAt` is skipped).
- **Restore merges, it does not replace**: `INSERT OR IGNORE` per row, with column names taken from
  the allowlists in `frontend/src/export/restore.ts` and never from the file. Health rows get the
  defaults from `withDefaults()`. An attachment row whose entry is absent is skipped, and a consent
  is inserted only when no row with the same `(kind, version, subject)` exists.
- **Genomes and documents**: a restore loads a genome only for someone with no genotypes yet, and
  keeps an original as a blob; attachment bytes travel beside a folder backup, never inside the
  snapshot, and are fetched from it.
- **Fixtures**: `mobile/fixtures/` (see its README). Every restore test opens `plain.hearth` and
  `encrypted.hearth` and compares the database with `journal.json`.

## Health log screen

The same features on both platforms, each drawn with its own platform's components:

- **Scope**: a row of person chips, "Everyone" first (`healthPage.everyone`), then each person.
- **Search** over title, body, body part, unit and tags (`filterHealthLog`). Android: a Material 3
  search field. iOS: `.searchable`.
- **Kind chips with counts** (`healthTable.allKinds`, `kind.*`), each kind in its own colour. The
  palette is in `frontend/src/styles.css` (`.kind-*`, light and dark).
- **Filters sheet** (a bottom sheet on Android, a sheet on iOS):
  - body part, tag and minimum severity (the person is the scope row above, not repeated here);
  - from/to dates, plus period presets of 7, 30 and 90 days and 12 months;
  - Clear, and "Show N".
  - The button that opens it shows how many filters are on (`panelFilterCount`).
- **Active filter chips**, each removable, then "n of m" and a "clear" action.
- **Sort**: a menu of key (date, person, kind, title, value, body part, severity) and direction,
  starting in `HEALTH_SORT_DEFAULT_DIR`, with empty values last whatever the direction
  (`sortHealthLog`).
- **Views**: cards (default) and table. The choice is remembered.
  - Cards: sorted by date, they sit under day headers ("Today", "Yesterday", or a formatted date
    with the year only when it isn't the current year).
  - Each card shows a kind badge, the person (in the Everyone scope), the time, the title, the
    value large on the trailing side, then body part, severity (amber at 4 and above, red at 7 and
    above), a text marker and the attachment count, and the tags as chips. Tapping a tag filters
    by it.
  - Table: a horizontally scrolling grid with the web's columns. Tapping a header sorts by it.
- **Detail**: tapping an entry opens a sheet with every field, the full text, the attachment names,
  "transcribed by {model}" when `source` is set, and Delete (confirmed).
- **Add entry**: Android uses an extended FAB, iOS a toolbar `+`. The form is type-first, like
  `HealthEntryForm`:
  - pick the kind, then fill person, date (default today), time (default now), title, value and
    second value and unit for a measurement, body part, severity 1–10 or unrated, tags, and text.
  - The first entry for a person asks for `import_document` consent, showing the text in
    `consent.json`, and records it as the web does.
- **First launch**: the `first_launch` consent, with statement 1 in the phone's own wording
  (`native.firstLaunchStorage`) because the web's speaks of a browser.
- **Empty state**: with no people, the screen offers **Restore a backup**. That opens the system
  file picker, asks for the passphrase when the file is encrypted, merges the file, and reports
  what was restored.

## Charts

Charts (ChartsPage.tsx, `charts/`) open over the Health tab: from the chart button in its top bar
with the last selection, or from "Chart over time" in an opened entry, on that entry's metrics for
its person over all time (the remembered selection is then left alone). The entry offers it when
it leads to numbers: a measurement, a lab result with a value, a rated symptom, or an unrated one
of a symptom that has ratings (`entryMetricKeys`).

- **Controls**: person chips in each person's fixed colour (`--series-1…8`, up to eight people),
  the time range (3 months, 1 year, 5 years, all), a picker of the metrics that have readings,
  grouped and searchable, and the "Reference values" switch.
- **One chart per metric**, drawn by hand (Compose `Canvas`, SwiftUI `Canvas`) like the web's SVG:
  a line and ringed markers per person, every chart on the same time range. Under each chart is
  the reading at one time: the latest, until a tap on the chart (on Android also a drag across it)
  picks another, which the chart marks with a dashed line. That text is also what a screen reader
  is given.
- **Zoom**, as on the web (`charts/zoom.ts`, ported as `Zoom.kt` and `ChartZoom.swift`): every
  chart shows the same part of the time range. Two fingers on a chart zoom around themselves and,
  moved together, move the window; a double tap shows everything again; the −, + and "Show all"
  chips next to the time range do the same without a gesture. One finger still scrolls the page.
  The value axis follows the readings in view, and a window is never shorter than a day.
- **Reference values** as on the web (`charts/reference.ts`): WHO growth curves for a child's
  weight, height, BMI and head circumference with the reading's percentile, and the curated
  ranges. The curves need the birth date, which the phones read but only the web sets (the phones
  edit the birth year); without it the ranges by age still work from the year.
- **Pure logic**: `charts/Series.kt` and `charts/Reference.kt`, `Charts/ChartSeries.swift` and
  `Charts/ChartReference.swift`, tested like the web's.

Narrower than the web, because the phones do not carry the lab catalogue: a lab result is charted
by its title and unit as printed (no unit conversion between labs, no printed range as a band), a
symptom by its severity only (not its scale and count details), and there is no table view or
choice of whose reference is drawn when several people share a chart (the first child with growth
curves, else anyone with a range).

Strings are the web keys. A string the web does not have yet is added to `frontend/src/i18n/en/`
and all nineteen locales, never hard-coded in native code.

## Not on the phones yet

The web app has grown since the phones were last brought level (the last full sync was 0.2.0,
2026-09-26). What follows is on the web and not here; the data for all of it is already in the
database and in backups, so nothing is lost when a backup passes through a phone, but the phone does
not show or edit it.

- **Lab results and the Import page** (ImportPage.tsx, LabReviewTable.tsx, TimelineImportDialog.tsx):
  the blood-test reader (`labs/`), the CSV timeline import with its column picker, and the analyte
  catalogue (`kb.analytes`, `kb.panels`, `kb.units`). A lab entry restored from a backup shows as a
  plain entry; its reference range, flag and printed value are kept. Charts therefore group lab
  results by title and unit (see "Charts").
- **Symptom details and sides**: of the structured details only the teeth are read and written
  (`details`, Teeth.kt / Teeth.swift); the others (stool form, cough type…) are kept as stored but
  not shown or asked for. The side is read (the body map counts and filters by it) but not asked
  for, and an entry's links to the kb's conditions are not shown (`conditions`). The Ask context
  pack line therefore omits details and side where the web's includes them (`describeEntry`).
- **The health-log CSV export** has fewer columns than the web's (`export/table.ts`).
- **Backup folder repair from older copies** (`backup/repair.ts`): filling a missing genome from a
  rotated copy or a conflict file when loading from the backup place.
