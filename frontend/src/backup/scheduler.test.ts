import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { Header } from '../export/container'
import * as folder from './folder'
import { backups } from './scheduler'

// The folder layer stands in for a browser folder handle: whatever it answers, forgetting must work.
vi.mock('./folder', () => ({
  permission: vi.fn(),
  reconnect: vi.fn(),
  forget: vi.fn(),
  save: vi.fn(),
  open: vi.fn(() => ({ read: vi.fn(async () => null), remove: vi.fn() })),
  deleteSnapshots: vi.fn(),
  removeDir: vi.fn(async () => 0),
  placeName: () => 'Google Drive',
  currentHeader: vi.fn(),
  supported: () => true,
}))
vi.mock('../db/repo', () => ({
  getMeta: vi.fn(async () => null),
  setMeta: vi.fn(),
  countAttachments: vi.fn(),
}))

const place = { kind: 'browser', handle: { name: 'Google Drive' } } as unknown as folder.Place
const choose = () => {
  // A folder chosen earlier and remembered, as after a restart.
  Object.assign(backups, { saved: { place, lastSeen: null, plain: true }, db: {} })
  Object.assign(backups, { status: { state: 'reconnect', name: 'Google Drive' } })
}

describe('forgetting the backup folder', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    choose()
  })

  it('forgets it even when the browser refuses the folder again, and keeps the files', async () => {
    vi.mocked(folder.permission).mockResolvedValue('prompt')
    vi.mocked(folder.reconnect).mockResolvedValue(null)
    const forgotten = vi.fn(async () => {})
    const r = await backups.forget(true, forgotten)
    expect(backups.status).toEqual({ state: 'none' })
    expect(folder.forget).toHaveBeenCalled()
    expect(forgotten).toHaveBeenCalled()
    expect(folder.deleteSnapshots).not.toHaveBeenCalled()
    expect(r.error).toBeTruthy()
  })

  it('forgets it when deleting the files fails, and says why', async () => {
    vi.mocked(folder.permission).mockResolvedValue('granted')
    vi.mocked(folder.deleteSnapshots).mockRejectedValue(new Error('the drive is offline'))
    const r = await backups.forget(true)
    expect(backups.status).toEqual({ state: 'none' })
    expect(folder.forget).toHaveBeenCalled()
    expect(r.error).toBe('the drive is offline')
  })

  it('does not bring the folder back when a check started before it answers late', async () => {
    let answer: (p: 'granted') => void = () => {}
    vi.mocked(folder.permission).mockImplementationOnce(() => new Promise((ok) => (answer = ok)))
    const checking = backups.refresh()
    await backups.forget(false)
    answer('granted')
    await checking
    expect(backups.status).toEqual({ state: 'none' })
    expect(folder.save).not.toHaveBeenCalled()
  })
})

describe('an older copy that holds what this database lost', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    choose()
  })
  const header = (device: string, generation: number) => ({ device, generation }) as Header
  const lostCopy = (device: string) =>
    (backups as unknown as { lostCopy(s: unknown, d: string): Promise<{ name: string } | null> }).lostCopy(
      (backups as unknown as { saved: unknown }).saved,
      device,
    )

  it('finds the newest copy written with our id that is ahead of the database', async () => {
    // An earlier version kept the id through Erase data, then rotated the full backup to .1.
    vi.mocked(folder.currentHeader).mockImplementation(async (_dir, name) =>
      name.endsWith('.1') ? header('me', 50) : name.endsWith('.2') ? header('me', 40) : null,
    )
    expect((await lostCopy('me'))?.name).toBe('hearth-backup.hearth.1')
  })

  it('leaves other devices’ copies alone, and looks only once when there is none', async () => {
    vi.mocked(folder.currentHeader).mockResolvedValue(header('other', 50))
    expect(await lostCopy('me')).toBeNull()
    expect(await lostCopy('me')).toBeNull()
    expect(folder.currentHeader).toHaveBeenCalledTimes(3)
  })
})
