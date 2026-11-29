/**
 * Trying again, for a backup folder that something else is also working in: a cloud drive's client
 * replacing the file we are reading, or still holding the one we want to write. Pure, so the rules
 * are tested without a folder.
 */

/** Waits between the tries of one file call. */
export const FILE_RETRY_MS = [200, 800, 2000]

/** Waits between automatic syncs after a failed one; the last one repeats, up to `SYNC_RETRIES`. */
const SYNC_RETRY_MS = [5_000, 15_000, 45_000, 120_000, 300_000]
const SYNC_RETRIES = 8

/**
 * How long after the `failures`-th failure in a row (from 0) the sync is tried again; null once
 * trying has not helped (a wrong passphrase, a folder that is gone) and it is the user's turn.
 */
export const syncRetryDelay = (failures: number): number | null =>
  failures >= SYNC_RETRIES ? null : SYNC_RETRY_MS[Math.min(Math.max(0, failures), SYNC_RETRY_MS.length - 1)]

const name = (e: unknown) => (e instanceof Error ? e.name : '')

/** The file or folder is not there: an answer, not a failure. */
export const absent = (e: unknown) => name(e) === 'NotFoundError' || name(e) === 'TypeMismatchError'

/**
 * Whether a failed file call may work a moment later. Not when the answer is final: the file is
 * not there, the browser took the folder's permission back, or the disk is full.
 */
export const transient = (e: unknown) =>
  !absent(e) && !['NotAllowedError', 'SecurityError', 'QuotaExceededError'].includes(name(e))

/** Runs `run`, again after each wait while it fails with something `transient`. */
export async function retried<T>(
  run: () => Promise<T>,
  waits: number[] = FILE_RETRY_MS,
  sleep: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
): Promise<T> {
  for (let attempt = 0; ; attempt++) {
    try {
      return await run()
    } catch (e) {
      if (attempt >= waits.length || !transient(e)) throw e
      await sleep(waits[attempt])
    }
  }
}
