# Hearth

**Your family's DNA and health record, on your own device.** Free, open source, no account and no
server: **[open Hearth in your browser](https://hearth-dna.github.io/)**.

<p>
  <img src="mobile/fastlane/metadata/android/en-US/images/phoneScreenshots/1_health.png" alt="The health log: lab results and symptoms for each family member" width="230">
  <img src="mobile/fastlane/metadata/android/en-US/images/phoneScreenshots/4_dna.png" alt="DNA findings from the reviewed knowledge base" width="230">
  <img src="mobile/fastlane/metadata/android/en-US/images/phoneScreenshots/3_people.png" alt="The family and its pedigree" width="230">
</p>

Hearth is a local-first family genome and health browser, built as a PWA with native Android and
iOS apps on the way.

- **Reads the raw DNA files you already have**: AncestryDNA, 23andMe, MyHeritage, FamilyTreeDNA,
  LivingDNA, Genotek, VCF and generic files, for the whole family at once.
- **Findings with evidence**: your genotypes against a hand-reviewed knowledge base
  (pharmacogenomics, cardiometabolic, traits), with a grade and sources for every statement.
- **A health log for everyone**: symptoms, measurements, lab results, diagnoses and medications,
  charted over time; children against the WHO growth curves.
- **A pedigree**, with Mendelian consistency checks and shared-genotype comparisons.
- **Ask on your terms**: build a context pack, read every line of it, then paste it into a chat
  assistant you already trust or send it with your own API key.
- **Private by design**: everything is stored **in the browser only**. There is no backend that
  could receive it, no analytics and no tracking. Every network call goes through one module, and
  a test fails if anything else opens a connection. Backups are encrypted files in a folder you
  choose.
- Twenty languages, light and dark themes, works offline.

Hearth is an informational tool, not a medical device.

Design: [`docs/design.md`](docs/design.md).
Hosting: GitHub Pages, and nothing else — see
[ADR 0005](docs/decisions/0005-github-pages-hosting.md). The site root is the landing page
(`landing/`); the app lives under `/app/` ([ADR 0011](docs/decisions/0011-landing-at-root-app-under-app.md)).

Licence: [GNU AGPL-3.0](LICENSE). The WHO growth tables in `kb/reviewed/growth/` are © World
Health Organization, reproduced with attribution for non-commercial use (`kb/README.md`). The body
drawing behind the health log's body map is from react-native-body-highlighter, © 2022 ELABBASSI
Hicham, MIT licence (notice in `frontend/src/components/bodyOutline.ts`).

## Backups in Google Drive, iCloud Drive or Dropbox

In Chrome, Edge or another Chromium browser on a computer, *Settings & export → Backup folder*
writes everything to a folder you choose after every change. Point it at a folder that Google Drive
for desktop, iCloud Drive, Dropbox or OneDrive keeps in sync, and choose the same folder on your
other computers. Hearth keeps the last three versions beside the current one
(`hearth-backup.hearth.1`, `.2`, `.3`).

**If the full backup ended up in `hearth-backup.hearth.1`** and `hearth-backup.hearth` is nearly
empty: before December 2026, *Erase data* followed by choosing the folder again could write the
erased, empty database over the backup and move the full one to `.1`. Current versions load the
folder before they write, disconnect the folder on *Erase data*, and load such a `.1` back by
themselves. If yours did not:

1. Open Hearth, then *Settings & export → Full dump → Import dump…* and pick
   `hearth-backup.hearth.1` in the backup folder. Nothing here is replaced; what is missing is
   added. Use the passphrase the backup was made with, if it has one.
2. If the people come back without their DNA, the Backup folder card offers *Load DNA files…*: pick
   the files in the folder's `genomes` subfolder.
3. The next backup writes everything into `hearth-backup.hearth` again.

Google Drive also keeps earlier versions of each file for 30 days (on drive.google.com: the file's
⋮ menu → *File information* → *Manage versions*). In Google Drive for desktop or iCloud Drive, keep
the backup folder available offline (Drive: *Available offline*, or mirror files instead of
streaming them; iCloud: *Keep Downloaded*), so Hearth never waits on a file that is still
downloading. More: [`docs/architecture/storage/backup-folder.md`](docs/architecture/storage/backup-folder.md).

## Repository layout

```
hearth/
├── frontend/      React + TypeScript + Vite PWA; SQLite WASM on OPFS; all analysis runs here
├── mobile/        native Android (Compose) and iOS (SwiftUI) apps with their own data layer (ADR 0010)
├── kb/            knowledge-base source (reviewed SNP entries) and build script → frontend/public/kb.json
├── landing/       the landing page at the site root, privacy and terms; the app is served under /app/
├── scripts/       dev helpers
└── docs/          architecture, decisions (ADRs), runbooks
```

## Getting started

```bash
make help              # every command with a one-line description
make frontend-install  # npm install
make dev               # Vite dev server in the background, opens the app
make dev-stop
make test              # Vitest
```

Supported raw-data formats: AncestryDNA, 23andMe, MyHeritage, FamilyTreeDNA, LivingDNA,
Genotek VCF, and any generic "rsid chromosome position genotype" text file. Compressed `.zip` /
`.gz` uploads are unpacked in the browser.
