import { describe, expect, it } from 'vitest'
import type { Header } from '../export/container'
import {
  attachmentsDirName,
  baseName,
  fileName,
  hasNewer,
  holdsOurs,
  mergeSeen,
  PHONE_COPY_MAX_MS,
  PHONE_COPY_QUIET_MS,
  phoneCopyDelay,
  phoneCopyName,
  phoneShareName,
  rotationPlan,
  sharedAction,
  sharedFiles,
  sharedKey,
  spareNames,
} from './naming'

const header = (device: string, generation: number): Header => ({
  format: 'hearth-dump',
  version: 2,
  generation,
  device,
  exported_at: '2026-09-14T10:00:00Z',
  encrypted: true,
})

describe('backup naming', () => {
  it('names the file per profile', () => {
    expect(baseName('default')).toBe('hearth-backup.hearth')
    expect(baseName('kids')).toBe('hearth-backup-kids.hearth')
  })

  it('names the backup file per profile unless the user chose a name', () => {
    expect(fileName('default')).toBe('hearth-backup.hearth')
    expect(fileName('kids', '  ')).toBe('hearth-backup-kids.hearth')
    expect(fileName('default', 'family')).toBe('family.hearth')
    expect(fileName('default', 'family.hearth')).toBe('family.hearth')
    expect(fileName('default', 'a/b')).toBe('hearth-backup.hearth')
  })

  it('finds the copies other devices saved beside the backup, and older phone names', () => {
    const names = [
      'hearth-backup.hearth',
      'hearth-backup.hearth.1',
      'hearth-backup (1).hearth',
      'hearth-backup 2.hearth',
      'hearth-phone.hearth',
      'hearth-phone 2.hearth',
      'hearth-phone-kids.hearth',
      'hearth-backup-2026-09-29-1402.hearth',
      'hearth-backup-kids.hearth',
      'hearth-backup-kids (1).hearth',
      'hearth-backup-kids-2026-09-30-0800.hearth',
      'hearth-phone-copy.hearth',
      'genomes',
      'README.txt',
    ]
    expect(sharedFiles(names, 'hearth-backup.hearth', 'default')).toEqual([
      'hearth-backup (1).hearth',
      'hearth-backup 2.hearth',
      'hearth-backup-2026-09-29-1402.hearth',
      'hearth-phone 2.hearth',
      'hearth-phone.hearth',
    ])
    expect(sharedFiles(names, 'hearth-backup-kids.hearth', 'kids')).toEqual([
      'hearth-backup-kids (1).hearth',
      'hearth-backup-kids-2026-09-30-0800.hearth',
      'hearth-phone-kids.hearth',
    ])
    expect(sharedFiles(['family.hearth', 'family (1).hearth'], 'family.hearth', 'default')).toEqual([
      'family (1).hearth',
    ])
  })

  it('gives each phone share a new name that only the computers read', () => {
    const at = new Date(2026, 9, 29, 17, 5, 12)
    expect(phoneShareName('default', at)).toBe('hearth-phone-2026-10-29-170512.hearth')
    expect(phoneShareName('kids', at)).toBe('hearth-phone-kids-2026-10-29-170512.hearth')
    const names = [
      'hearth-backup.hearth',
      phoneShareName('default', at),
      'hearth-phone-2026-10-29-170512 (1).hearth',
      phoneShareName('kids', at),
      'hearth-phone-copy.hearth',
    ]
    expect(sharedFiles(names, 'hearth-backup.hearth', 'default')).toEqual([
      'hearth-phone-2026-10-29-170512 (1).hearth',
      'hearth-phone-2026-10-29-170512.hearth',
    ])
    expect(sharedFiles(names, 'hearth-backup-kids.hearth', 'kids')).toEqual([
      'hearth-phone-kids-2026-10-29-170512.hearth',
    ])
  })

  it('knows a shared snapshot by name and header, so one saved over it counts as new', () => {
    expect(sharedKey('hearth-phone.hearth', header('phone', 4))).toBe('hearth-phone.hearth|phone|4')
    expect(sharedKey('hearth-phone.hearth', header('phone', 5))).not.toBe(
      sharedKey('hearth-phone.hearth', header('phone', 4)),
    )
    expect(sharedKey('notes.hearth', null)).toBe('notes.hearth')
  })

  it('leaves a shared snapshot it cannot open for later, and passes over what is not a backup', () => {
    const plain = { ...header('phone', 3), encrypted: false }
    expect(sharedAction(header('phone', 3), true, false)).toBe('later')
    expect(sharedAction(header('phone', 3), true, true)).toBe('load')
    expect(sharedAction(plain, true, false)).toBe('load')
    expect(sharedAction(null, true, false)).toBe('load')
    expect(sharedAction(null, false, true)).toBe('ignore')
  })

  it('rewrites the phone copy a minute after the last backup, at most ten minutes behind', () => {
    expect(phoneCopyDelay(7, 7, 0, 0)).toBeNull()
    expect(phoneCopyDelay(7, undefined, 0, 0)).toBe(PHONE_COPY_QUIET_MS)
    expect(phoneCopyDelay(8, 7, 1000, 5000)).toBe(PHONE_COPY_QUIET_MS)
    expect(phoneCopyDelay(8, 7, 0, PHONE_COPY_MAX_MS - 10_000)).toBe(10_000)
    expect(phoneCopyDelay(8, 7, 0, PHONE_COPY_MAX_MS + 5000)).toBe(0)
  })

  it('plans rotation oldest first and never beyond the keep count', () => {
    const base = 'hearth-backup.hearth'
    expect(rotationPlan([], base)).toEqual([])
    expect(rotationPlan([base], base)).toEqual([{ from: base, to: `${base}.1` }])
    expect(rotationPlan([base, `${base}.1`, `${base}.2`, `${base}.3`], base, 3)).toEqual([
      { from: `${base}.2`, to: `${base}.3` },
      { from: `${base}.1`, to: `${base}.2` },
      { from: base, to: `${base}.1` },
    ])
  })

  it('lists older copies oldest-last, then conflict files newest-first', () => {
    const base = 'hearth-backup.hearth'
    expect(
      spareNames(
        [
          base,
          `${base}.3`,
          `${base}.1`,
          'README.txt',
          'hearth-backup.conflict-aa-2026-09-01-10-00-00.hearth',
          'hearth-backup.conflict-bb-2026-09-20-10-00-00.hearth',
          'hearth-backup-kids.hearth.1',
          `${base}.1.tmp`,
        ],
        base,
      ),
    ).toEqual([
      `${base}.1`,
      `${base}.3`,
      'hearth-backup.conflict-bb-2026-09-20-10-00-00.hearth',
      'hearth-backup.conflict-aa-2026-09-01-10-00-00.hearth',
    ])
  })

  it('offers a load when the folder is ahead of what we loaded', () => {
    expect(hasNewer(header('B', 5), 'A', null, 3)).toBe(true)
    expect(hasNewer(header('B', 5), 'A', { device: 'B', generation: 5 }, 3)).toBe(false)
    expect(hasNewer(header('B', 7), 'A', { device: 'B', generation: 5 }, 3)).toBe(true)
    expect(hasNewer(null, 'A', null, 3)).toBe(false)
  })

  it('takes our own snapshot as ours only while the database holds what it wrote', () => {
    // Written here and still here: nothing to load.
    expect(hasNewer(header('A', 7), 'A', null, 7)).toBe(false)
    expect(hasNewer(header('A', 7), 'A', { device: 'A', generation: 7 }, 9)).toBe(false)
    // The database lost it (erased by an earlier version, or replaced) but kept the id: the full
    // backup must be loaded, never rotated away by a write of the near-empty database.
    expect(hasNewer(header('A', 50), 'A', null, 2)).toBe(true)
    expect(hasNewer(header('A', 50), 'A', { device: 'A', generation: 50 }, 2)).toBe(true)
  })
})

describe('attachmentsDirName', () => {
  it('is shared by default and separate per profile', () => {
    expect(attachmentsDirName('default')).toBe('attachments')
    expect(attachmentsDirName('mum')).toBe('attachments-mum')
  })
})

describe('the single-file copy for a phone', () => {
  it('is never taken for a snapshot, a rotation or a spare', () => {
    const names = [phoneCopyName('default'), phoneCopyName('family-b'), 'hearth-backup.hearth.1']
    expect(spareNames(names, baseName('default'))).toEqual(['hearth-backup.hearth.1'])
    expect(spareNames(names, baseName('family-b'))).toEqual([])
    expect(rotationPlan(names, baseName('default')).map((x) => x.from)).not.toContain(
      phoneCopyName('default'),
    )
  })

  it("knows when a loaded snapshot already holds this device's last write", () => {
    const theirs = { ...header('phone', 9), seen: { me: 4, third: 2 } }
    expect(holdsOurs(theirs, 'me', 4)).toBe(true)
    expect(holdsOurs(theirs, 'me', 3)).toBe(true)
    // Written without having loaded our newest: the union goes back.
    expect(holdsOurs(theirs, 'me', 5)).toBe(false)
    // A writer from before `seen` was kept, a device that never wrote, no snapshot at all.
    expect(holdsOurs(header('phone', 9), 'me', 4)).toBe(false)
    expect(holdsOurs(theirs, 'me', undefined)).toBe(false)
    expect(holdsOurs(null, 'me', 4)).toBe(false)
    expect(holdsOurs(header('me', 4), 'me', 4)).toBe(true)
  })

  it('remembers the newest snapshot loaded from each other device', () => {
    const theirs = { ...header('phone', 9), seen: { me: 4, third: 2, old: 1 } }
    expect(mergeSeen({ old: 7 }, theirs, 'me')).toEqual({ phone: 9, third: 2, old: 7 })
    expect(mergeSeen(undefined, header('phone', 3), 'me')).toEqual({ phone: 3 })
  })
})
