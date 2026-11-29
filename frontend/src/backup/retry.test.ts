import { describe, expect, it } from 'vitest'
import { absent, retried, syncRetryDelay, transient } from './retry'

const failure = (name: string) => new DOMException('x', name)
const noSleep = async () => {}

describe('backup retries', () => {
  it('tells a missing file and a final refusal from a failure worth another try', () => {
    expect(absent(failure('NotFoundError'))).toBe(true)
    expect(transient(failure('NotFoundError'))).toBe(false)
    expect(transient(failure('NotAllowedError'))).toBe(false)
    expect(transient(failure('QuotaExceededError'))).toBe(false)
    expect(transient(failure('NotReadableError'))).toBe(true)
    expect(transient(failure('NoModificationAllowedError'))).toBe(true)
    expect(transient(new Error('anything else'))).toBe(true)
  })

  it('tries a file call again until it works', async () => {
    let calls = 0
    const r = await retried(
      async () => {
        if (++calls < 3) throw failure('NotReadableError')
        return 'ok'
      },
      [1, 1, 1],
      noSleep,
    )
    expect([r, calls]).toEqual(['ok', 3])
  })

  it('gives up after the last wait, and at once on a final answer', async () => {
    let calls = 0
    const busy = async () => {
      calls++
      throw failure('NotReadableError')
    }
    await expect(retried(busy, [1, 1], noSleep)).rejects.toThrow()
    expect(calls).toBe(3)
    calls = 0
    const gone = async () => {
      calls++
      throw failure('NotFoundError')
    }
    await expect(retried(gone, [1, 1], noSleep)).rejects.toThrow()
    expect(calls).toBe(1)
  })

  it('waits longer after each failed sync, then leaves it to the user', () => {
    expect(syncRetryDelay(0)).toBe(5_000)
    expect(syncRetryDelay(1)).toBe(15_000)
    expect(syncRetryDelay(7)).toBe(300_000)
    expect(syncRetryDelay(8)).toBeNull()
  })
})
