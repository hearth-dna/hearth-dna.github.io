# Backup folder: USB sticks and synced cloud folders

## What the user sees

Settings gains a **Backup folder** card:

- *Choose folder…* opens the browser's directory picker. The user points it at `E:\hearth` on a
  USB stick, or at `~/Google Drive/hearth`, `~/Dropbox/hearth`, and so on.
- After choosing, the card shows the folder name, the passphrase field (required unless "store
  unencrypted" is ticked, with the existing plaintext warning), the time of the last backup and a
  *Back up now* button.
- **Autosave** is on by default once a folder is chosen: every change (import, health-log entry,
  note, consent) schedules a backup after a short quiet period.
- **Restore** is automatic: a backup in the folder newer than what this browser has seen is loaded
  at start, when the app comes back to the foreground, and before every backup (see *Newer data
  wins* below). A second PC gets the data by choosing the same folder; *Load from folder* forces it.
- The folder is remembered across launches. On the next launch Chrome asks once whether to allow
  access again (or not at all after the user picks "Allow on every visit", Chrome 122+); until it
  is re-granted the card shows *Reconnect folder*.

Browsers without the directory picker (phones, Safari, Firefox) get the share-sheet variant
below. Feature detection is `'showDirectoryPicker' in window`.

## Phones and other browsers: the share sheet

No mobile browser can mount a folder, so there a backup is a file the user hands on:

- **Back up…** builds the same snapshot (same passphrase rule, same envelope) and opens the system
  share sheet with it (`navigator.share({ files })`), where the user picks Google Drive, Files →
  Google Drive, or any other app. The name is new each time, `hearth-phone-2026-10-29-170512.hearth`
  (`phoneShareName`), never the folder's own file: Drive's share target adds a file rather than
  replacing one, so sharing under `hearth-backup.hearth` left several files of that name, and
  rclone shows only one of them (whichever it lists), so two computers ended up writing different
  ones. No share title either: Drive saves it as a `.txt` beside the file.
- **Load backup…** is a file input without `accept` (iOS greys out unknown extensions); the
  system picker browses Drive. Loading is the same union-by-id restore as Import dump.
- **The round trip with a computer.** A phone saves its snapshot into the computer's folder (Files
  → Google Drive); the computer, at its next sync, loads it as a copy beside its own backup and
  its next backup writes the union into `hearth-backup.hearth`, which only computers and the phone
  apps (through the provider's API, updating the file in place) write. The computer loads every
  copy beside the backup (`sharedFiles`: the phone's names, the " (1)" a drive adds when a name is
  taken, and the names earlier versions wrote),
  remembering by name, device and generation which it has loaded (`sharedKey` in
  `Saved.loadedShared`); the files stay. One the passphrase here does not open is named on the
  card and tried again when the passphrase changes; it never stops the folder's own backups. A
  phone file sealed with a passphrase in an unencrypted folder asks for it on the computer, whose
  passphrase box stays open for that. A phone that loads an unencrypted backup with no passphrase
  set shares unencrypted from then on, as a computer follows its folder (and a computer follows a
  plaintext file a phone saved). Back on the phone, *Load backup* on `hearth-backup.hearth`
  brings in the computer's changes; the first time, while the phone has no DNA, it selects
  `hearth-phone-copy.hearth` with it (see below). A phone browser cannot do this by itself: it
  holds no folder access between visits, so each direction takes a tap.
- The header button tracks whether anything changed since the last backup file ("Back up" /
  "Backed up 14:02") and makes a new one on click. There is no autosave: sharing needs a tap.
- Where files cannot be shared the file is downloaded instead, with a hint to upload it from the
  Drive app. Chrome on Android shares only an allowlist of media types, so it downloads. iOS
  Safari and desktop Safari get the share sheet. (The phone apps are native and keep their own
  backup places, ADR 0010.)
- `navigator.share` needs a fresh click and building a large snapshot can outlast it; the built
  file then waits (`status.file`) and the button becomes *Share*.
- What this browser remembers (last snapshot shared, when, plaintext choice) sits in the same
  `hearth-handles` IndexedDB store under `<profile>:shared`, not in SQLite, where writing it would
  bump the generation it is compared against. No consent record: like Export dump, every file is
  one the user explicitly hands over.

**The phone apps** (ADR 0008, 0010) use the system document picker.
Above it, when the build is set up for them, sit **Google Drive**, **Dropbox** and **iCloud Drive**
buttons (ADR 0009): the same folder layout, reached through the providers' APIs or the iCloud
container; encrypted when a passphrase is set, and following the backup already there when not.
The card offers *Choose folder…*, *Create backup file…* and *Open backup file…* — file first on
Android, where the picker lists Google Drive, Dropbox and OneDrive (behind its ☰ menu) only for
files, and folder first on iOS, where iCloud Drive lends folders. A folder behaves
exactly as below; a single file — what Google Drive and Dropbox on Android lend — holds only the
snapshot, with no rotations and no attachments. The native apps write the same files as
`folder.ts`, behind the same `Dir` shape (`backup/Dir.kt` with `Saf.kt` and `CloudDir.kt` on
Android; `Backup/` on iOS).

## Layout in the folder

```
<folder>/
  hearth-backup.hearth        ← current snapshot (see dump-v2.md): header, manifest, journal
  hearth-backup.hearth.1      ← previous snapshot
  hearth-backup.hearth.2      ← the one before (ROTATIONS = 3)
  genomes/<sha256>.txt.gz     ← one per genome file the manifest names, written once
  attachments/<sha256>.att    ← one per document attached to a health log entry
  README.txt                  ← "This folder is written by Hearth (<url>). Files are encrypted
                                 with your passphrase / plaintext. Open <url> and choose this
                                 folder to restore."
```

On Google Drive and Dropbox there are no `.1`/`.2` copies: the provider keeps every earlier
version of `hearth-backup.hearth` itself, and each copy would cost a download and an upload of the
whole snapshot.

Rotation is by copy (handles on removable media cannot be renamed portably), oldest first, and
only then is the current file overwritten, so a crash mid-write leaves `.1` intact and the
truncated current file fails to open rather than silently restoring something partial.

Multiple families on one stick: the profile name is part of the file name only when the profile
is not `default` (`hearth-backup-<profile>.hearth`), so the common case stays tidy. The
attachments folder follows the same rule (`attachments-<profile>/`), so *Forget folder → delete
files* never takes the other family's documents with it.

**Attachments are sidecars, not snapshot content.** The snapshot is rewritten in full every few
seconds and kept in three rotations; documents inside it would be copied four times over on every
edit, which is why the journal carries only the `attachment` rows and the bytes sit beside it.
Each file is named after the sha256 of its content and written once:

- Content addressing means two computers writing the same name write the same bytes, so a sidecar
  cannot conflict the way the snapshot can.
- The set to write is recomputed each run as `wanted − present` (`attachments/sidecar.ts`), so a
  reformatted stick, a cloud client that dropped a file, or documents attached while the folder
  was unreachable all heal on the next backup. A run copies at most 25 files or 100 MB and
  continues on the next one, so an autosave never sits on the folder for minutes.
- Sidecars are never rotated and never deleted, even when the entry goes: the rotated snapshots
  beside them may still refer to the document. They go when the user forgets the folder and asks
  for its files to be deleted. `README.txt` says so.
- Encryption matches the snapshot: each file is the same `HRTH1` envelope used by the dump, with
  one PBKDF2 derivation per run rather than per file (600 k iterations × a hundred documents
  would block the tab for a minute). With *store unencrypted* the raw original is written, which
  also makes the folder readable as an ordinary archive of documents.
- Pulling back (`loadFromFolder`, or *Fetch documents*) hashes every file again before storing it:
  the name is a claim about the content, and a folder is something other programs can write to.
  A row whose bytes are nowhere shows in the log as "not on this device" rather than failing.

## Behaviour details

**Handle persistence.** `FileSystemDirectoryHandle` is structured-cloneable; it is stored in a
tiny IndexedDB database (`hearth-handles`, one record per profile). This is the one place outside
SQLite the app keeps state, because a handle cannot be put in SQLite. On launch:
`handle.queryPermission({mode:'readwrite'})` → if `'granted'`, autosave is live; if `'prompt'`,
show *Reconnect folder* which calls `requestPermission` (must run from a click).

**Autosave.** `backup/scheduler.ts` subscribes to `Database.onChange`, debounces 5 s, then builds
the container and writes. Only a write that changed rows counts, so startup cleanups do not. A
switch in the card turns it off (`Saved.auto`, default on). Whether the folder is behind is known
from `meta.generation` against the generation last written or loaded; when it is, and automatic
sync is on, the next start or reconnect syncs without waiting for another edit.

**Header Sync button.** `components/SyncButton.tsx` shows the state in a word and a colour:
synced, syncing soon, not synced, syncing, passphrase needed, reconnect, failed. Its hint (the
tooltip; a long press on the phones) names the backup file and, once read, when any device last wrote it (the snapshot header's
`exported_at`), so a newer write from another device shows there.
A click syncs: a newer copy is loaded first (a union by id, so nothing here is lost), then this
browser's state is written. States that need a
decision open Settings. Folder reads time out after 10 s, so a stuck cloud mount shows "Sync
failed" instead of blocking the app.

**Cost: genomes beside the snapshot.** Genomes are nearly all of a backup (a family of eight is
~40 MB) and change only on import, so a folder snapshot does not carry them: its manifest lists
each one (`external_genomes: true`) and the bytes sit in `genomes/<sha256>.txt.gz`, written once
before the first snapshot that names them, encrypted like the attachment sidecars. Each file's
hash is computed once and remembered in `meta`, so building a snapshot after an edit reads no
genome at all, and the upload is the journal alone — kilobytes instead of the whole family on
every change. A restore fetches a genome only for a person the device has no genotypes for,
checks it against the manifest, and skips (to retry on the next load) one the folder does not
have yet. The manual dump, the portable archive and a single-file backup still embed everything;
a reader without this change refuses a folder snapshot with "missing genomes/…" rather than
restoring it without its genomes.

A folder snapshot loaded as a single file (a phone browser picking `hearth-backup.hearth` from a
cloud drive, or Settings' dump import) has nothing beside it to fetch from. The restore names
those people (`elsewhere`) instead of skipping them silently, and the backup card offers
**Load DNA files…**: the user picks the files in the `genomes` folder, which are opened with the
passphrase if sealed and matched to the manifest by content hash, so a renamed copy still counts.

A phone's file picker selects within one folder, and the genomes sit in a subfolder, so one
selection cannot reach both. Two ways give it one file: the computer keeps
`hearth-phone-copy.hearth` in the folder (everything, genomes inside), and a `.zip` of the whole
folder is opened on load. The phone copy is the whole family each time, so it follows the snapshot
at a distance rather than with every autosave: a minute after the last backup, and never more than
ten minutes behind (`phoneCopyDelay`), only when the database moved past the generation it holds
(`Saved.phoneCopyGen`), and a failed write is retried, never an error. From a zip only the
current snapshot and the genome files are taken. A picked genome that nothing lists is still matched through its `source_file` row, which carries the
hash of the original's text.

**Newer data wins** (the simple rule, until real conflict resolution exists). Before any write,
and at start and on returning to the foreground, the app reads the folder snapshot's header (the
first few hundred bytes are plaintext: format, generation, device, exported_at, even when the
payload is encrypted). If another device wrote a generation this browser has not seen, that
snapshot is loaded first — a union by id (`INSERT OR IGNORE`), so records only here survive, a
record both sides have keeps this device's version, and only a person's deletion travels (below) —
and only then is the union written back. No conflict copies, no
prompt. Loading a plaintext snapshot needs no passphrase; an encrypted one waits for it.

**Deleting a person travels.** A union alone would bring them back from the next snapshot that still
has them. So the deletion is recorded in `person_deletion(person_id, n)` and goes out in the
journal's `deletions`: an odd `n` is deleted, an even one brought back, and the higher of two
devices' counts wins (no clocks). A load first merges the file's counts, removes whoever they
delete, and then leaves those people out of what it adds, on every way in (folder, shared file,
picked file, archive, dump v1). A deletion wins over an edit made to that person elsewhere. The way
back is a backup file the user picks by hand: the app names the people it left out and asks. Apps
from before this ignore `deletions` and still hold the person, so every device needs the update.
Deleting an entry, a document or a link still does not travel. The rule is in
`frontend/src/db/deletions.ts`; `Repo.kt` and `Repo.swift` port it.

**Writing back only what is missing.** A device that loads a snapshot writes the union back only
when the folder lacks something of its own. Each snapshot's header says which snapshots of the
other devices its writer had loaded (`seen`: device → generation); a device that had no changes of
its own and finds its last write there is level with the folder (`Saved.level`) and writes nothing.
Without this every load was followed by a write, which the other device then loaded and wrote back
in turn: two full transfers per device each time one came to the foreground, and two writers
meeting in the same file. A snapshot from a version that does not write `seen` is answered the old
way, with a write. (Web and iOS; Android still always writes back.)

**Failures that pass.** A cloud drive's client replaces and holds files while it syncs, and a
phone's first request after a wake often meets a dead connection. So a file call is tried again a
few times (`backup/retry.ts`; `CloudDirs.send` on iOS, also for the provider's 429 and 5xx), a file
that cannot be read is an error and never taken for "no backup yet" (which would let a write go
over it), and a failed write is abandoned rather than closed half-written. A sync that still fails
is tried again by itself after 5 s, 15 s, 45 s, 2 min, then every 5 min, eight times; what only the
user can mend (a wrong passphrase, a sign-in that ran out) is not. On iOS a sync under way keeps
running when the app is left (a background task), and a change still waiting out its quiet period
is backed up at that moment.

**Forgetting the folder** (*Forget folder* on the card, or revoking *Backing up to a folder* in
Settings' consent list, which does the same) never depends on the folder. This browser's record
goes, the consent is withdrawn and every timer and retry for the folder stops before any file is
touched, so it works with the folder unreachable, a cloud mount hung, or its permission lapsed (the
*Reconnect* state every Chrome restart leaves). Deleting the files is the optional part after it:
a lapsed permission is asked for again within the same click, the deletion gets a minute, and
when it cannot happen the card says the folder is forgotten but its files are still there.
A sync that was running against the forgotten (or a replaced) folder finishes without writing
its state back; when it ends it starts the new folder's first sync, which waited for it.

**Never overwrite what was not loaded.** A write rotates the folder's file to `.1`, and nothing
loads a rotated copy, so whatever it held and this database lacks would be lost from the sync.
Three rules keep that from happening:

- *A device id stands for the database, not the browser.* A snapshot with this device's id is
  taken as already here only while the database is at or past its generation; one ahead of it
  means the database lost what it wrote, and it is loaded like another device's (`hasNewer`, the
  same in all three apps). After loading one the local generation is raised past it, so the next
  write is newer for the devices that loaded the old one.
- *Erase data starts a new device id and disconnects the backup folder* (its files stay). Before
  December 2026 it kept both: the emptied database kept writing under the old id, so the folder's
  full snapshot read as its own and was never loaded, and the next write (once the folder was
  chosen again, or the generation passed the old one) put the empty database in
  `hearth-backup.hearth` and the full one in `.1`.
- *The header is read again just before the rotation*: a cloud drive can put another device's
  snapshot in place between the load and the write. A changed header means load again, then write.

A folder already in that state heals by itself on the web: once per folder per session the
rotated copies are looked at, and the newest one written with this device's id and ahead of the
database (`lostCopy`) is loaded, after which the union is written back. Where that cannot apply (a
browser with another id), the user loads `hearth-backup.hearth.1` with *Import dump…* and then the
genome files with *Load DNA files…*; the README walks through it.

**Google Drive for desktop and iCloud Drive.** Both can keep a file in the cloud only and fetch it
on first read (Drive's "stream files", iCloud's "Optimise Mac Storage"), and both replace a file
while they sync it. A read that waits longer than 10 s ends as "Sync failed" and is tried again; a
folder kept available offline (Drive: *Available offline* or "mirror files"; iCloud: *Keep
Downloaded*) avoids the wait. Google Drive keeps 30 days of earlier versions of every file,
`hearth-backup.hearth` included; iCloud Drive keeps none, so there the `.1`–`.3` rotations are the
only history. The rules above are Hearth's own and hold on any folder; the iCloud case is described
from how its client works and has not been tried end to end yet.

**Missing genomes.** A snapshot is never written with a manifest entry whose bytes are neither in
the zip nor, for `external_genomes`, beside it. A file that lacks one anyway (a bad copy, a
partial sync) still opens: the missing genome is left out and everything else restores. Loading
from the folder first looks for the missing path in the older copies (`.1`, `.2`, `.3`) and any
conflict files an older version left; paths are content hashes, so a match is the same file.
People whose genome no copy has are listed in the backup card and in the import message, with the
fix: import their raw file again.

**Synced-folder specifics.** Google Drive for desktop, Dropbox and OneDrive all sync a rewritten
file within seconds; a 5 MB file is trivial. Two clients writing the same path concurrently
produce a provider "conflicted copy"; the generation header makes those diagnosable. The
`README.txt` never contains personal data. The app does not detect what syncs the folder and
does not need to.

**Genetic data on removable media.** The default passphrase requirement is the mitigation. The
consent table gets one new kind, `backup_folder` (version 1, subject = folder name, never the
path), granted when a folder is chosen; revoking forgets the handle and offers to delete the
backup files in the folder (best effort, then tells the user to check the stick).

## Security

- No network. The File System Access API is a user-gesture, per-origin permission; nothing else
  can read the handle.
- Files are the dump v2 envelope: AES-GCM, PBKDF2 600k (already in `dump.ts`). Header fields
  outside the ciphertext are format, version, generation, device id (random UUID, not a machine
  identifier), export time, whether the payload is encrypted, and `seen`: the device ids and
  generations of the snapshots the writer had loaded. No names, no counts.
- Sidecar names are content hashes and carry no file names: the document's own name, its type and
  its size live only in the `attachment` row, inside the encrypted snapshot. Someone who finds the
  stick learns how many documents exist and their hashes — enough to confirm possession of a file
  they already hold, not to learn anything new.
- In the browser the passphrase lives in `sessionStorage` (this tab, until it closes); autosave
  requires it to have been entered once since launch. If it has not, the card shows *Enter
  passphrase to resume backups* instead of silently doing nothing. In the phone apps, where the OS
  ends the app in the background at will, it is kept across restarts: sealed with an Android
  Keystore key (`Secrets.kt`) or in the iOS Keychain, on this device only; *Forget* clears it. It protects the copy that leaves the device; the data on the device is the app's own.

## As built

- `backup/naming.ts` (pure, tested): file names, rotation plan, `hasNewer`. `backup/folder.ts`: picker, IndexedDB place store, permissions, read/write/rotate,
  over a `Dir` backed by a browser directory handle. The phones' equivalents are their own code
  (ADR 0010), tested against an in-memory `Dir` (`DirTest.kt`).
  `backup/scheduler.ts`: the app-wide `backups` singleton the card renders.
- `attachments/{sidecar,crypto,mirror}.ts`: sidecar naming and the diff (pure, tested), the
  per-run seal/open, and the push/pull the scheduler calls after a snapshot and after a restore.
- Consent kind `backup_folder` (still version 1: mirroring encrypted documents beside the snapshot
  is the promise it already makes); *Forget folder* revokes it and offers to delete the snapshots
  and the attachments folder.
- Not exercised end to end in this session: the directory picker needs a real click in a real
  Chromium window, so choose a temporary folder and try *Back up now* / *Load from folder* by hand.
