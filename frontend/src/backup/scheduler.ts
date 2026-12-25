import { mirrorAttachments, pullAttachments } from '../attachments/mirror'
import { missingLocally } from '../attachments/store'
import { Database } from '../db/db'
import { countAttachments, getMeta, listPersons, setMeta } from '../db/repo'
import { type GenomeEntry, type Header, readHeader } from '../export/container'
import {
  type Elsewhere,
  isDumpFile,
  type Progress,
  type RestoreResult,
  restoreBytes,
  restoreContainer,
  restoreGenome,
} from '../export/restore'
import { folderSnapshot, snapshotBytes } from '../export/snapshot'
import * as folder from './folder'
import { expandArchives, genomeLoader, mirrorGenomes, pickFor, readPickedGenomes } from './genomes'
import {
  attachmentsDirName,
  fileName,
  genomesDirName,
  hasNewer,
  holdsOurs,
  mergeSeen,
  phoneCopyDelay,
  phoneCopyName,
  phoneShareName,
  ROTATIONS,
  rotatedName,
  type Seen,
  sharedAction,
  sharedFiles,
  sharedKey,
  spareNames,
} from './naming'
import { openRepaired } from './repair'
import { syncRetryDelay } from './retry'
import { shareOrDownload } from './share'

/**
 * App-wide backup state: the remembered folder, the passphrase, a debounced autosave after every
 * write, and the one sync rule there is for now: **newer data in the folder is loaded first**, at
 * start, whenever the app comes back to the foreground, and before every backup. Loading is a union
 * by id (restore.ts), so nothing here is lost: a record both sides have keeps this device's
 * version. Deleting a person does travel (db/deletions.ts), and wins over a change made to them
 * elsewhere; deleting anything else does not. Real conflict resolution is future work. One instance
 * per page; the Settings card renders whatever `status` says and calls the actions.
 *
 * Browsers without a folder picker (phones, Safari, Firefox) get the `manual` state instead: a
 * snapshot is handed to the share sheet on request and a saved one is loaded from a file, and the
 * status only tracks whether anything changed since the last one.
 */
type Missing = { id: string; name: string }[]

/** What `loadFiles` brought in, for the card's message. */
export interface LoadResult {
  /** Backup files among the picked ones; 0 when only genome files were picked. */
  dumps: number
  name: string
  people: number
  genomes: number
  exportedAt: string
  /** Genome files taken, by file name, with whose DNA each was. */
  dna: { file: string; name: string }[]
  /** Picked files that were neither a backup nor a genome of anyone in this browser. */
  unused: string[]
  /** Sealed files the passphrase did not open. */
  unopened: string[]
  /** People the backups still have who were deleted earlier, and so were left out. */
  deleted: Missing
}

/** Genomes a loaded snapshot keeps in its folder's `genomes`; kept until their files are picked. */
const ELSEWHERE_KEY = 'genomes-elsewhere'

/** What forgetting a folder did to its files; `error` says why they are still there. */
export interface Forgotten {
  snapshots: number
  attachments: number
  error: string | null
}

export type Status =
  | {
      state: 'manual'
      /** When this browser last shared or downloaded a snapshot (ISO). */
      lastAt: string | null
      /** This browser has changes no shared snapshot has. */
      dirty: boolean
      /** A snapshot that is built but still waits for a tap to open the share sheet. */
      file: string | null
      step: 'building' | 'loading' | null
      missing: Missing
    }
  | { state: 'none' }
  | { state: 'reconnect'; name: string }
  | { state: 'needs-passphrase'; name: string }
  | {
      state: 'ready'
      name: string
      /** An automatic backup is scheduled. */
      pending: boolean
      /** This browser has changes the folder does not have yet. */
      dirty: boolean
      lastAt: string | null
      /** The backup file in the folder, and when any device last wrote it (ISO; null: none yet). */
      file: string
      updatedAt: string | null
      /** Attached documents this browser has not copied to the folder yet. */
      attachmentsPending: number
      /** Attached documents this browser has a row for but not the bytes. */
      attachmentsMissing: number
      /** People whose genome file the last loaded snapshot and its spares all lacked. */
      missing: Missing
      /** Snapshots a phone shared into the folder that the passphrase here does not open. */
      unopened: string[]
    }
  | { state: 'writing'; name: string; step: 'loading' | 'building' | 'writing' | 'attachments' }
  | { state: 'error'; name: string; message: string }

const DEBOUNCE_MS = 5000
/** A folder on a stuck network or cloud mount can hang every file call; never wait on it forever. */
const FOLDER_TIMEOUT_MS = 10_000

function withTimeout<T>(p: Promise<T>, ms: number, what: string): Promise<T> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`${what} did not respond within ${ms / 1000} s`)), ms)
    p.then(
      (v) => {
        clearTimeout(timer)
        resolve(v)
      },
      (e) => {
        clearTimeout(timer)
        reject(e)
      },
    )
  })
}
const PASS_KEY = (profile: string) => `hearth:${profile}:backup-pass`

class Backups {
  private db!: Database
  private appVersion = ''
  private profile = 'default'
  private saved: folder.Saved | null = null
  private timer: ReturnType<typeof setTimeout> | null = null
  private phoneTimer: ReturnType<typeof setTimeout> | null = null
  /** When the phone copy first fell behind the database; caps how long a burst of edits defers it. */
  private phoneBehindSince: number | null = null
  /** Tries again after a failed sync; `failures` counts them in a row and stretches the wait. */
  private retryTimer: ReturnType<typeof setTimeout> | null = null
  private failures = 0
  private busy = false
  private missing: Missing = []
  private elsewhere: Elsewhere[] = []
  /** Shared snapshots this passphrase did not open; tried again once it changes. */
  private sharedLater: string[] = []
  /** Set when the browser has no folder picker; see the `manual` status. */
  private shared: folder.Shared | null = null
  private built: { name: string; bytes: Uint8Array; seen: Seen } | null = null
  /** Folders whose older copies were looked at for data this database lost (`lostCopy`). */
  private readonly copiesChecked = new WeakSet<folder.Saved>()
  private readonly listeners = new Set<() => void>()
  private readonly pulledListeners = new Set<() => void>()
  status: Status = { state: 'none' }

  async start(db: Database, appVersion: string): Promise<void> {
    this.db = db
    this.appVersion = appVersion
    this.profile = Database.profile()
    if (folder.supported()) this.saved = await folder.loadSaved(this.profile)
    else this.shared = (await folder.loadShared(this.profile)) ?? { lastSeen: null, plain: false }
    try {
      this.elsewhere = JSON.parse((await getMeta(db, ELSEWHERE_KEY)) ?? '[]')
    } catch {
      this.elsewhere = []
    }
    // The folder is known before it answers: show it, and that it is being read, from the start.
    if (this.saved) this.checking(this.name)
    db.onChange(() => this.request())
    // Back in the foreground: another device may have written meanwhile.
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') void this.refresh()
    })
    // Reading the folder can be slow (a cloud mount) or hang; startup must not wait for it.
    void this.refresh()
  }

  subscribe(l: () => void): () => void {
    this.listeners.add(l)
    return () => this.listeners.delete(l)
  }

  /** Called after data from the folder was loaded, so the pages show it without a reload. */
  onPulled(l: () => void): () => void {
    this.pulledListeners.add(l)
    return () => this.pulledListeners.delete(l)
  }

  private set(s: Status) {
    this.status = s
    if (s.state === 'ready') this.failures = 0
    for (const l of this.listeners) l()
  }

  /**
   * The folder is about to be read with nothing to show for it yet (at start, or after a failure):
   * say so, rather than look like no folder was chosen or leave the old error up for the wait.
   */
  private checking(name: string): void {
    if (this.status.state === 'none' || this.status.state === 'error')
      this.set({ state: 'writing', name, step: 'loading' })
  }

  /**
   * A sync failed. Most failures pass by themselves (a cloud drive's client busy with the file, a
   * mount that was asleep), so it is tried again without the user, a little later each time.
   */
  private fail(name: string, e: unknown): void {
    this.set({ state: 'error', name, message: e instanceof Error ? e.message : String(e) })
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.retryTimer = null
    const wait = syncRetryDelay(this.failures++)
    if (wait === null) return
    this.retryTimer = setTimeout(() => {
      this.retryTimer = null
      if (this.status.state === 'error') void this.refresh()
    }, wait)
  }

  /**
   * Whether `saved` is still the chosen folder. Work started for a folder that was forgotten or
   * replaced meanwhile (a slow cloud mount answers long after the click) must not write its state
   * back: it would put the old folder on the card again, or into the new folder's record.
   */
  private owns(saved: folder.Saved | null): saved is folder.Saved {
    return saved !== null && this.saved === saved
  }

  private cancelRetry(): void {
    if (this.retryTimer) clearTimeout(this.retryTimer)
    this.retryTimer = null
    this.failures = 0
  }

  /** Stops everything waiting to run against the current folder, before it is replaced or dropped. */
  private stopAll(): void {
    this.cancelPending()
    this.cancelPhoneCopy()
    this.cancelRetry()
    this.phoneBehindSince = null
    this.sharedLater = []
    this.missing = []
  }

  /**
   * Ends a run. One that outlived its folder (forgotten or replaced while it ran) held `busy`, so
   * the new folder's first sync stood aside: run it now.
   */
  private release(saved: folder.Saved): void {
    this.busy = false
    if (!this.owns(saved) && this.saved) void this.refresh()
  }

  get name(): string {
    return this.saved ? folder.placeName(this.saved.place) : ''
  }

  /** Where every read and write goes. */
  private get dir(): folder.Dir {
    if (!this.saved) throw new Error('no folder chosen')
    return folder.open(this.saved.place)
  }

  /** The single-file copy, DNA inside, that a phone loads beside the backup the first time. */
  get phoneCopy(): string {
    return phoneCopyName(this.profile)
  }

  /** The backup file every device reads and writes; the same name on all of them. */
  get file(): string {
    return fileName(this.profile, (this.saved ?? this.shared)?.fileName)
  }

  /**
   * Renames the backup file (empty: the default). The folder's file under the new name is another
   * backup, so nothing counts as seen from it yet; the old file stays where it is.
   */
  async setFileName(name: string): Promise<void> {
    const chosen = name.trim() || undefined
    if (this.shared) {
      this.shared.fileName = chosen
      this.built = null
      await folder.saveShared(this.profile, this.shared)
    } else if (this.saved) {
      this.saved.fileName = chosen
      this.saved.lastSeen = null
      this.saved.level = null
      this.saved.wrote = undefined
      await folder.save(this.profile, this.saved)
    }
    await this.refresh()
  }

  get plain(): boolean {
    return (this.shared ?? this.saved)?.plain ?? false
  }

  get auto(): boolean {
    return this.saved?.auto ?? true
  }

  async setAuto(auto: boolean): Promise<void> {
    if (!this.saved) return
    this.saved.auto = auto
    await folder.save(this.profile, this.saved)
    if (auto) this.request()
    else {
      this.cancelPending()
      this.cancelPhoneCopy()
    }
    await this.refresh()
  }

  private cancelPending(): void {
    if (this.timer) clearTimeout(this.timer)
    this.timer = null
  }

  private cancelPhoneCopy(): void {
    if (this.phoneTimer) clearTimeout(this.phoneTimer)
    this.phoneTimer = null
  }

  passphrase(): string {
    try {
      return sessionStorage.getItem(PASS_KEY(this.profile)) ?? ''
    } catch {
      return ''
    }
  }

  /** Kept for the tab's session only. */
  setPassphrase(p: string): void {
    this.built = null
    this.sharedLater = []
    try {
      if (p) sessionStorage.setItem(PASS_KEY(this.profile), p)
      else sessionStorage.removeItem(PASS_KEY(this.profile))
    } catch {}
    void this.refresh()
  }

  async setPlain(plain: boolean): Promise<void> {
    if (this.shared) {
      this.shared.plain = plain
      this.built = null
      await folder.saveShared(this.profile, this.shared)
      return this.refresh()
    }
    if (!this.saved) return
    this.saved.plain = plain
    await folder.save(this.profile, this.saved)
    await this.refresh()
  }

  /**
   * The newest older copy (`.1`…) that holds what this database lost: written with this device's id
   * and ahead of it. Only an earlier version could leave one: it kept the id through Erase data and,
   * on the next write, rotated the full backup there and put the empty database in its place. Such
   * a copy is loaded like a newer snapshot, which heals the folder. Looked at once per folder.
   */
  private async lostCopy(
    saved: folder.Saved,
    device: string,
  ): Promise<{ name: string; header: Header } | null> {
    if (this.copiesChecked.has(saved)) return null
    const generation = await this.generation()
    const dir = this.dir
    let best: { name: string; header: Header } | null = null
    for (let n = 1; n <= ROTATIONS; n++) {
      const name = rotatedName(this.file, n)
      const header = await withTimeout(folder.currentHeader(dir, name), FOLDER_TIMEOUT_MS, this.name)
      if (header?.device === device && header.generation > Math.max(generation, best?.header.generation ?? 0))
        best = { name, header }
    }
    if (!best) this.copiesChecked.add(saved)
    return best
  }

  /**
   * Re-derives the status from the folder, and loads a newer snapshot when there is one. Needs no
   * passphrase for that when the snapshot is not encrypted (a backup made without one); writing
   * back always does, unless the user chose plaintext for a folder they manage.
   */
  async refresh(): Promise<void> {
    if (this.shared) return this.refreshShared()
    const saved = this.saved
    if (!saved) return this.set({ state: 'none' })
    const name = this.name
    const granted = (await folder.permission(saved.place)) === 'granted'
    if (!this.owns(saved)) return
    if (!granted) return this.set({ state: 'reconnect', name })
    const device = (await getMeta(this.db, 'device')) ?? ''
    if (!this.owns(saved)) return
    this.checking(name)
    let current: Awaited<ReturnType<typeof folder.currentHeader>>
    try {
      current = await withTimeout(folder.currentHeader(this.dir, this.file), FOLDER_TIMEOUT_MS, name)
    } catch (e) {
      return this.owns(saved) ? this.fail(name, e) : undefined
    }
    if (!this.owns(saved)) return
    // Follow the folder: with no passphrase here and an unencrypted backup there (the other device
    // chose not to use one), keep writing it unencrypted rather than stop syncing. Unticking
    // "store unencrypted" and setting a passphrase encrypts from the next backup on.
    if (current && !current.encrypted && !this.passphrase() && !saved.plain) {
      saved.plain = true
      await folder.save(this.profile, saved)
    }
    const newer = hasNewer(current, device, saved.lastSeen, await this.generation())
    const lost = newer ? null : await this.lostCopy(saved, device).catch(() => null)
    if (!this.owns(saved)) return
    if (((newer && current?.encrypted) || lost?.header.encrypted) && !this.passphrase())
      return this.set({ state: 'needs-passphrase', name })
    // A phone's snapshot waiting in the folder is read in the same sync; one it cannot open is left
    // for later and never holds up the folder's own backups.
    const shared = await withTimeout(this.sharedNames(), FOLDER_TIMEOUT_MS, name).catch(() => [])
    if (!this.owns(saved)) return
    if (newer || lost || shared.length) {
      // Newer data wins, without asking: pull it in, then write the union back when there is
      // anything of ours to add.
      if (!this.busy) void this.sync()
      return
    }
    if (!this.plain && !this.passphrase()) return this.set({ state: 'needs-passphrase', name })
    await this.pruneMissing()
    const dirty = await this.behind()
    // Counted from the database, never by listing the folder: refresh runs often and a cloud
    // mount is slow enough that a scan here would stall the whole card.
    const blobs = (await countAttachments(this.db)).blobs
    const attachmentsMissing = (await missingLocally(this.db)).length
    if (!this.owns(saved)) return
    this.set({
      state: 'ready',
      name,
      pending: this.timer !== null,
      dirty,
      lastAt: saved.lastAt ?? null,
      file: this.file,
      updatedAt: current?.exported_at ?? null,
      attachmentsPending: Math.max(0, blobs - (saved.mirrored ?? 0)),
      attachmentsMissing,
      missing: this.missing,
      unopened: this.sharedLater.map((k) => k.split('|')[0]),
    })
    // Changes made while the folder was unreachable (or before a reload) go out without waiting
    // for the next edit.
    if (dirty && this.auto && !this.timer && !this.busy) this.request()
    // The phone copy follows the snapshot once the folder has everything; a timer a closed tab
    // lost is set again here.
    else if (!dirty && this.auto) await this.schedulePhoneCopy()
  }

  private async refreshShared(): Promise<void> {
    if (!this.shared) return
    await this.pruneMissing()
    const device = (await getMeta(this.db, 'device')) ?? ''
    this.set({
      state: 'manual',
      lastAt: this.shared.lastAt ?? null,
      dirty: await this.dirty(device, this.shared.lastSeen),
      file: this.built?.name ?? null,
      step: this.status.state === 'manual' ? this.status.step : null,
      missing: this.missing,
    })
  }

  private setStep(step: 'building' | 'loading' | null): void {
    if (this.status.state === 'manual') this.set({ ...this.status, step })
  }

  /** The missing-genomes notices go away once that person has a genome (imported by hand) or is deleted. */
  private async pruneMissing(): Promise<void> {
    const has = async (id: string) =>
      (
        await this.db.query(
          `SELECT 1 WHERE EXISTS (SELECT 1 FROM genotype WHERE person_id = ?)
             OR NOT EXISTS (SELECT 1 FROM person WHERE id = ?)`,
          [id, id],
        )
      ).length > 0
    for (const m of [...this.missing]) if (await has(m.id)) this.missing = this.missing.filter((x) => x !== m)
    const left: Elsewhere[] = []
    for (const e of this.elsewhere) if (!(await has(e.entry.person_id))) left.push(e)
    if (left.length !== this.elsewhere.length) await this.setElsewhere(left)
  }

  /** People whose genome files a loaded snapshot keeps beside itself and nobody has picked yet. */
  get elsewhereNames(): Missing {
    return this.elsewhere.map((x) => ({ id: x.entry.person_id, name: x.name }))
  }

  private async setElsewhere(list: Elsewhere[]): Promise<void> {
    this.elsewhere = list
    await setMeta(this.db, ELSEWHERE_KEY, list.length ? JSON.stringify(list) : null)
  }

  private async generation(): Promise<number> {
    return Number((await getMeta(this.db, 'generation')) ?? 0)
  }

  /** Whether this browser has anything the folder may lack (`Saved.level`). */
  private async behind(): Promise<boolean> {
    const level = this.saved?.level
    return level == null || (await this.generation()) > level
  }

  /** Whether the database changed since this browser last shared or loaded the snapshot `seen`. */
  private async dirty(device: string, seen: Seen | null | undefined): Promise<boolean> {
    const generation = Number((await getMeta(this.db, 'generation')) ?? 0)
    return !seen || seen.device !== device || generation > seen.generation
  }

  /** Choose (or replace) the folder. Must run from a click; backing out changes nothing. */
  async choose(): Promise<void> {
    const place = await folder.pick()
    if (!place) return
    this.stopAll()
    this.saved = { place, lastSeen: null, plain: false, auto: true }
    await folder.save(this.profile, this.saved)
    await this.refresh()
  }

  async reconnect(): Promise<void> {
    const saved = this.saved
    if (!saved) return
    const place = await folder.reconnect(saved.place)
    if (!place || !this.owns(saved)) return
    saved.place = place
    await folder.save(this.profile, saved)
    await this.refresh()
  }

  /**
   * Forgets the folder and, if asked, deletes the backup files in it. Forgetting never depends on
   * the folder: it is this browser's record, and goes even when the folder cannot be reached, its
   * permission has lapsed or the deletion fails. Must run from a click, so that a lapsed permission
   * can be asked for again before deleting. `forgotten` runs once the folder is forgotten and before
   * its files are deleted.
   */
  async forget(deleteFiles: boolean, forgotten: () => Promise<void> = async () => {}): Promise<Forgotten> {
    const saved = this.saved
    const base = this.file
    // Asked first, while the click still counts as one: the browser drops the permission at restart.
    let granted = false
    if (saved && deleteFiles) {
      granted =
        (await folder.permission(saved.place).catch(() => 'prompt')) === 'granted' ||
        (await folder.reconnect(saved.place).catch(() => null)) !== null
    }
    this.stopAll()
    this.saved = null
    await folder.forget(this.profile)
    this.setPassphrase('')
    this.set({ state: 'none' })
    // Before the files: deleting them on a slow cloud mount can take a minute.
    await forgotten()
    if (!saved || !deleteFiles) return { snapshots: 0, attachments: 0, error: null }
    if (!granted) return { snapshots: 0, attachments: 0, error: 'NotAllowedError' }
    const dir = folder.open(saved.place)
    let snapshots = 0
    let attachments = 0
    try {
      await withTimeout(
        (async () => {
          snapshots = await folder.deleteSnapshots(dir, base)
          attachments = await folder.removeDir(dir, attachmentsDirName(this.profile))
          snapshots += await folder.removeDir(dir, genomesDirName(this.profile))
          if (await dir.read(phoneCopyName(this.profile))) {
            await dir.remove(phoneCopyName(this.profile))
            snapshots++
          }
        })(),
        6 * FOLDER_TIMEOUT_MS,
        saved.place.handle.name,
      )
    } catch (e) {
      return { snapshots, attachments, error: e instanceof Error ? e.message : String(e) }
    }
    return { snapshots, attachments, error: null }
  }

  /**
   * A change happened. With automatic sync on, a backup follows after a quiet period (debounced so
   * a burst of writes, like an import, produces one snapshot); with it off, the header just shows
   * that there are unsynced changes.
   */
  request(): void {
    if (this.shared) {
      // A snapshot built before this change would be stale by the time it is shared.
      this.built = null
      if (!this.busy) void this.refresh()
      return
    }
    if (!this.saved || this.status.state === 'none') return
    if (!this.auto) {
      if (this.status.state === 'ready') this.set({ ...this.status, dirty: true })
      return
    }
    this.cancelPending()
    this.timer = setTimeout(() => {
      this.timer = null
      void this.backupNow()
    }, DEBOUNCE_MS)
    if (this.status.state === 'ready') this.set({ ...this.status, pending: true, dirty: true })
  }

  /**
   * Brings in whatever the folder has that this device has not seen, then writes this device's
   * state back: the header's Sync button, and what `refresh` does when it finds newer data.
   */
  async sync(onProgress: Progress = () => {}): Promise<void> {
    if (this.busy) return
    this.cancelPending()
    const pulled = await this.pullIfNewer(onProgress)
    if (pulled === 'failed') return
    // After a pull the union is ahead of the folder only if this device had something of its own.
    await this.backupNow()
  }

  /**
   * Loads the folder's snapshot when it is newer than what this device last saw. 'failed' means the
   * status already says why (a wrong passphrase, an unreadable file).
   */
  private async pullIfNewer(onProgress: Progress): Promise<'pulled' | 'current' | 'failed'> {
    const saved = this.saved
    if (!saved) return 'current'
    const name = this.name
    this.busy = true
    this.checking(name)
    try {
      const device = (await getMeta(this.db, 'device')) ?? ''
      // A folder that hangs here would leave `busy` set, and every later sync a silent no-op.
      const current = await withTimeout(folder.currentHeader(this.dir, this.file), FOLDER_TIMEOUT_MS, name)
      const newer = hasNewer(current, device, saved.lastSeen, await this.generation())
      const lost = newer ? null : await this.lostCopy(saved, device)
      const shared = await withTimeout(this.sharedNames(), FOLDER_TIMEOUT_MS, name)
      if (!this.owns(saved)) return 'failed'
      if (!newer && !lost && !shared.length) return 'current'
      this.set({ state: 'writing', name, step: 'loading' })
      if (newer || lost) await this.pull(onProgress, lost?.name)
      await this.loadShared(shared, onProgress)
      return 'pulled'
    } catch (e) {
      if (this.owns(saved)) this.fail(name, e)
      return 'failed'
    } finally {
      this.release(saved)
    }
  }

  /** Writes a snapshot now, after loading anything newer the folder holds. */
  async backupNow(): Promise<void> {
    const saved = this.saved
    if (!saved || this.busy) return
    this.cancelPending()
    const name = this.name
    const granted = (await folder.permission(saved.place)) === 'granted'
    if (!this.owns(saved)) return
    if (!granted) return this.set({ state: 'reconnect', name })
    if ((await this.pullIfNewer(() => {})) === 'failed' || !this.owns(saved)) return
    const pass = this.passphrase()
    if (!this.plain && !pass) return this.set({ state: 'needs-passphrase', name })
    const device = (await getMeta(this.db, 'device')) ?? ''
    // Nothing of ours the folder lacks (a pull just brought it level): no write, no new rotation.
    if (!(await this.behind())) return this.refresh()
    if (!this.owns(saved)) return
    this.busy = true
    this.set({ state: 'writing', name, step: 'building' })
    let again = false
    try {
      const base = this.file
      const dir = this.dir
      const key = this.plain ? undefined : pass
      // Genomes beside the snapshot, written once; after an edit this writes the journal alone.
      const snap = await folderSnapshot(this.db, this.appVersion, key, saved.merged)
      if (!this.owns(saved)) return
      this.set({ state: 'writing', name, step: 'writing' })
      await mirrorGenomes(dir, this.db, this.profile, snap.files, key ?? null)
      // Looked at again just before it is rotated away: a cloud drive may have put another
      // device's snapshot in place since it was loaded. That one is loaded first, never overwritten.
      const now = await withTimeout(folder.currentHeader(dir, base), FOLDER_TIMEOUT_MS, name)
      if (hasNewer(now, device, saved.lastSeen, await this.generation())) {
        again = true
        return
      }
      await folder.writeSnapshot(dir, base, snap.bytes, location.origin)
      if (!this.owns(saved)) return
      // The generation the snapshot holds, not the one now: an edit made while it was written
      // is not in it and goes out with the next.
      saved.lastSeen = { device, generation: snap.generation }
      saved.level = saved.wrote = snap.generation
      saved.lastAt = new Date().toISOString()
      await folder.save(this.profile, saved)
      this.set({ state: 'writing', name, step: 'attachments' })
      await this.mirror()
    } catch (e) {
      if (this.owns(saved)) this.fail(name, e)
      return
    } finally {
      this.release(saved)
      if (again && this.owns(saved)) void this.sync()
    }
    await this.refresh()
  }

  /**
   * Copies documents the folder does not have yet. Deliberately not fatal: the journal is already
   * written by this point, and a folder that refuses a file must not cost the user the snapshot.
   */
  private async mirror(): Promise<void> {
    const saved = this.saved
    if (!saved) return
    try {
      const dir = this.dir
      const r = await withTimeout(
        mirrorAttachments(dir, this.db, this.profile, this.plain ? null : this.passphrase()),
        FOLDER_TIMEOUT_MS,
        this.name,
      )
      const sub = await dir.subdir(attachmentsDirName(this.profile))
      const mirrored = sub ? (await sub.names()).length : r.written
      if (!this.owns(saved)) return
      saved.mirrored = mirrored
      await folder.save(this.profile, saved)
    } catch {
      // Left for the next backup; `attachmentsPending` keeps saying there is work to do.
    }
  }

  private async schedulePhoneCopy(): Promise<void> {
    const saved = this.saved
    if (!saved) return
    const generation = Number((await getMeta(this.db, 'generation')) ?? 0)
    if (!this.owns(saved)) return
    const now = Date.now()
    const delay = phoneCopyDelay(generation, saved.phoneCopyGen, this.phoneBehindSince ?? now, now)
    this.cancelPhoneCopy()
    if (delay === null) {
      this.phoneBehindSince = null
      return
    }
    this.phoneBehindSince ??= now
    this.phoneTimer = setTimeout(() => {
      this.phoneTimer = null
      void this.writePhoneCopy()
    }, delay)
  }

  /**
   * Writes a single-file copy of everything, genomes inside, into the folder, for a phone to load
   * in one selection (`phoneCopyName`). It is the whole family every time, which the folder
   * snapshot avoids uploading after each change, so it follows the snapshot at a distance
   * (`phoneCopyDelay`). Deliberately not fatal, like `mirror`: the snapshot is already written.
   */
  private async writePhoneCopy(): Promise<void> {
    const saved = this.saved
    if (!saved) return
    // A backup is running; it ends in a refresh, which schedules the copy again.
    if (this.busy) return
    const pass = this.passphrase()
    if (!this.plain && !pass) return
    this.busy = true
    try {
      const generation = Number((await getMeta(this.db, 'generation')) ?? 0)
      const bytes = await snapshotBytes(this.db, this.appVersion, this.plain ? undefined : pass)
      // The whole family in one file: give a cloud mount longer than for the small files.
      await withTimeout(this.dir.write(phoneCopyName(this.profile), bytes), 6 * FOLDER_TIMEOUT_MS, this.name)
      if (!this.owns(saved)) return
      saved.phoneCopyGen = generation
      this.phoneBehindSince = null
      await folder.save(this.profile, saved)
    } catch {
      // Tried again a quiet period from now, never in a loop.
      this.phoneBehindSince = Date.now()
    } finally {
      this.release(saved)
    }
    // An edit made meanwhile found the folder busy; this sends it on.
    await this.refresh()
  }

  /** Fetches documents this browser has rows for but not bytes (after restoring on a new PC). */
  async pullNow(): Promise<{ pulled: number; missing: number }> {
    if (!this.saved) return { pulled: 0, missing: 0 }
    const r = await pullAttachments(this.dir, this.db, this.profile, this.plain ? null : this.passphrase())
    await this.refresh()
    return r
  }

  /** Loads the folder's current snapshot into this browser (union by id, see restore.ts). */
  async loadFromFolder(onProgress: Progress): Promise<RestoreResult> {
    this.busy = true
    let r: RestoreResult
    try {
      r = await this.pull(onProgress)
      await this.loadShared(await this.sharedNames(), onProgress)
    } finally {
      this.busy = false
    }
    await this.refresh()
    return r
  }

  /** The load itself: the snapshot, then its documents; remembers what was seen. */
  private async pull(onProgress: Progress, from?: string): Promise<RestoreResult> {
    const saved = this.saved
    if (!saved) throw new Error('no folder chosen')
    const base = this.file
    const dir = this.dir
    const device = (await getMeta(this.db, 'device')) ?? ''
    const wasLevel = !(await this.behind())
    const bytes = await dir.read(from ?? base)
    if (!bytes) throw new Error(`no ${from ?? base} in ${this.name}`)
    // A plaintext snapshot needs no passphrase; an encrypted one says so if it is missing.
    const pass = this.passphrase() || undefined
    const loadGenome = await genomeLoader(dir, this.profile, pass ?? null)
    // An older snapshot that lost genome files is filled from the copies beside it.
    const c = await openRepaired(
      bytes,
      pass,
      spareNames(await dir.names(), base),
      (n) => dir.read(n),
      onProgress,
    )
    const r = await restoreContainer(this.db, c, onProgress, loadGenome)
    this.missing = r.missing
    onProgress('restore.pullingAttachments')
    await pullAttachments(dir, this.db, this.profile, this.passphrase() || null)
    const header = readHeader(bytes)
    // A snapshot with this device's id that was ahead of the database (it lost what it wrote): the
    // count goes past it, so the next write is newer for the devices that loaded that one.
    if (header?.device === device && header.generation > (await this.generation()))
      await setMeta(this.db, 'generation', String(header.generation))
    // The data is in either way (a union adds, never takes); only the record belongs to the folder.
    if (!this.owns(saved)) return r
    if (header) {
      saved.lastSeen = { device: header.device, generation: header.generation }
      saved.merged = mergeSeen(saved.merged, header, device)
    }
    // Level with the folder when this browser had nothing new and the snapshot already held its
    // last write: then there is nothing to write back, and the other device has nothing to load
    // again. (An edit made in the moment the load ran counts as synced until the next one.)
    // An older copy is not what the folder's file holds: that one still lacks it, so a write follows.
    // Nor does one that still has someone deleted here (an app from before deletions were recorded).
    const level =
      !from && wasLevel && !r.deleted.length && holdsOurs(header, device, saved.wrote)
        ? await this.generation()
        : null
    if (!this.owns(saved)) return r
    saved.level = level
    await folder.save(this.profile, saved)
    for (const l of this.pulledListeners) l()
    return r
  }

  /** Snapshots phones shared into the folder that this browser has not loaded yet. */
  private async sharedNames(): Promise<string[]> {
    if (!this.saved) return []
    const dir = this.dir
    const done = new Set([...(this.saved.loadedShared ?? []), ...this.sharedLater])
    const out: string[] = []
    for (const n of sharedFiles(await dir.names(), this.file, this.profile))
      if (!done.has(sharedKey(n, await folder.currentHeader(dir, n)))) out.push(n)
    return out
  }

  /**
   * Loads what a phone without folder access saved into the folder through the share sheet (union
   * by id, like any load). The next backup writes it into the folder's own snapshot, which the
   * phone loads back: the round trip a phone browser can make.
   */
  private async loadShared(names: string[], onProgress: Progress): Promise<void> {
    const saved = this.saved
    if (!saved || !names.length) return
    const dir = this.dir
    const pass = this.passphrase() || undefined
    for (const n of names) {
      if (!this.owns(saved)) return
      const bytes = await dir.read(n).catch(() => null)
      // Unreadable for now (the drive is still fetching it): the next sync tries again.
      if (!bytes) continue
      const header = readHeader(bytes)
      const key = sharedKey(n, header)
      const action = sharedAction(header, isDumpFile(bytes), !!pass)
      if (action === 'later') {
        this.sharedLater.push(key)
        continue
      }
      if (action === 'load') {
        try {
          await restoreBytes(this.db, bytes, pass, onProgress)
          // What a phone shared is not in the folder's own snapshot until this browser writes it.
          saved.level = null
        } catch {
          // Sealed with another passphrase, or damaged: shown on the card, tried again later.
          this.sharedLater.push(key)
          continue
        }
      }
      const have = new Set(await dir.names())
      if (!this.owns(saved)) return
      const kept = (saved.loadedShared ?? []).filter(
        (x) => x.split('|')[0] !== n && have.has(x.split('|')[0]),
      )
      saved.loadedShared = [...kept, key]
      await folder.save(this.profile, saved)
    }
    for (const l of this.pulledListeners) l()
  }

  /**
   * Builds a snapshot (unless one is already waiting) and hands it to the share sheet, or
   * downloads it where files cannot be shared. Must run from a click. When building took so long
   * that the browser no longer counts the click, the snapshot waits in `status.file` for another.
   */
  async shareNow(): Promise<'shared' | 'downloaded' | 'waiting' | 'cancelled' | undefined> {
    if (!this.shared || this.busy) return
    const pass = this.passphrase()
    if (!this.plain && !pass) return
    if (!this.built) {
      this.busy = true
      this.setStep('building')
      try {
        const bytes = await snapshotBytes(this.db, this.appVersion, this.plain ? undefined : pass)
        const device = (await getMeta(this.db, 'device')) ?? ''
        const generation = Number((await getMeta(this.db, 'generation')) ?? 0)
        this.built = { name: phoneShareName(this.profile, new Date()), bytes, seen: { device, generation } }
      } finally {
        this.busy = false
        this.setStep(null)
      }
    }
    const built = this.built
    try {
      const how = await shareOrDownload(built.bytes, built.name)
      this.built = null
      this.shared.lastSeen = built.seen
      this.shared.lastAt = new Date().toISOString()
      await folder.saveShared(this.profile, this.shared)
      return how
    } catch (e) {
      if (e instanceof DOMException && e.name === 'NotAllowedError') return 'waiting'
      if (e instanceof DOMException && e.name === 'AbortError') return 'cancelled'
      throw e
    } finally {
      await this.refresh()
    }
  }

  /**
   * Loads what the user picked, in one go: backup files (union by id, see restore.ts) and the
   * genome files a folder snapshot keeps in its `genomes` folder, recognised by content. Genomes
   * not among them are remembered (in `meta`, so a reload keeps them) until their files are picked.
   */
  async loadFiles(
    files: File[],
    onProgress: Progress = () => {},
    passphrase = this.passphrase(),
  ): Promise<LoadResult> {
    if (this.busy) throw new Error('a backup is in progress')
    this.busy = true
    this.setStep('loading')
    try {
      const picked = expandArchives(
        await Promise.all(
          files.map(async (f) => ({ name: f.name, bytes: new Uint8Array(await f.arrayBuffer()) })),
        ),
      )
      let dumps = picked.filter((f) => isDumpFile(f.bytes))
      let rest = picked.filter((f) => !dumps.includes(f))
      // One file that is neither (an older dump v1, or something else): the restore says which.
      if (!dumps.length && rest.length === 1 && !this.elsewhere.length) [dumps, rest] = [rest, []]
      const out: LoadResult = {
        dumps: dumps.length,
        name: '',
        people: 0,
        genomes: 0,
        exportedAt: '',
        dna: [],
        unused: [],
        unopened: [],
        deleted: [],
      }
      const same = (a: Elsewhere, b: Elsewhere) =>
        a.entry.person_id === b.entry.person_id && a.entry.sha256 === b.entry.sha256
      let elsewhere = this.elsewhere
      const missing: Missing = []
      for (const d of dumps) {
        // Genomes beside a folder snapshot come back as `elsewhere`, matched below like any other.
        const r = await restoreBytes(this.db, d.bytes, passphrase || undefined, onProgress)
        out.name = d.name
        out.people += r.people
        out.genomes += r.genomes
        out.exportedAt = r.exportedAt
        missing.push(...r.missing)
        out.deleted.push(...r.deleted.filter((p) => !out.deleted.some((x) => x.id === p.id)))
        elsewhere = [...elsewhere.filter((x) => !r.elsewhere.some((y) => same(x, y))), ...r.elsewhere]
      }
      // Follow the folder, as a computer does: with no passphrase here and an unencrypted backup
      // loaded, the next one shared stays unencrypted, so the computer can read it back.
      if (
        this.shared &&
        !passphrase &&
        !this.shared.plain &&
        dumps.some((d) => readHeader(d.bytes)?.encrypted === false)
      ) {
        this.shared.plain = true
        await folder.saveShared(this.profile, this.shared)
      }
      const genomes = await readPickedGenomes(
        rest.map((f) => f.bytes),
        passphrase || null,
      )
      // Someone deleted since their snapshot was loaded waits for no genome.
      const people = new Set((await listPersons(this.db)).map((p) => p.id))
      elsewhere = elsewhere.filter((x) => people.has(x.entry.person_id))
      const used = new Set<number>()
      const left: Elsewhere[] = []
      for (const x of elsewhere) {
        const at = pickFor(x, genomes)
        if (at < 0) {
          left.push(x)
          continue
        }
        used.add(at)
        const has = await this.db.query('SELECT 1 FROM genotype WHERE person_id=? LIMIT 1', [
          x.entry.person_id,
        ])
        if (!has.length) {
          await restoreGenome(this.db, x.entry, (genomes[at] as { gz: Uint8Array }).gz, onProgress, {
            n: out.dna.length + 1,
            total: elsewhere.length,
          })
          out.genomes++
        }
        out.dna.push({ file: rest[at].name, name: x.name })
      }
      // Nothing listed them (their snapshot was loaded by an older version, before the list was
      // kept): an original is still known by its source_file row, which has its text's hash.
      const took = new Set<string>()
      for (const [i, g] of genomes.entries()) {
        if (!g || used.has(i)) continue
        const sf = await this.db.one(
          `SELECT s.id, s.person_id, s.provider, s.build, p.display_name, p.label
           FROM source_file s JOIN person p ON p.id = s.person_id WHERE s.sha256 = ? LIMIT 1`,
          [g.textSha],
        )
        if (!sf) continue
        used.add(i)
        const personId = sf.person_id as string
        took.add(personId)
        const has = await this.db.query('SELECT 1 FROM genotype WHERE person_id=? LIMIT 1', [personId])
        if (!has.length) {
          const entry: GenomeEntry = {
            path: '',
            sha256: g.sha256,
            person_id: personId,
            source_file_id: sf.id as string,
            provider: sf.provider as GenomeEntry['provider'],
            build: sf.build as string,
            kind: 'original',
          }
          await restoreGenome(this.db, entry, g.gz, onProgress, {
            n: out.dna.length + 1,
            total: genomes.length,
          })
          out.genomes++
        }
        out.dna.push({ file: rest[i].name, name: (sf.display_name as string) || (sf.label as string) })
      }
      await this.setElsewhere(left.filter((x) => !took.has(x.entry.person_id)))
      if (dumps.length) this.missing = missing
      out.unused = rest.filter((_, i) => !used.has(i) && genomes[i]).map((f) => f.name)
      out.unopened = rest.filter((_, i) => !genomes[i]).map((f) => f.name)
      for (const l of this.pulledListeners) l()
      return out
    } finally {
      this.busy = false
      this.setStep(null)
      await this.refresh()
    }
  }
}

export const backups = new Backups()
