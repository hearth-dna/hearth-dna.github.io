import { useSyncExternalStore } from 'react'
import type { ItemKey } from './recommend'

/**
 * What Ask AI carries from page to page: the question, the records already in the context pack,
 * and the records ticked on the page that is open (`offered`, by the list that ticked them).
 * Opening Ask moves the ticked ones into the pack. Kept in memory only: record keys and a
 * question, gone on reload; nothing here leaves the device.
 */
export interface Basket {
  question: string
  keys: ItemKey[]
  offered: Record<string, ItemKey[]>
}

const EMPTY: Basket = { question: '', keys: [], offered: {} }

/** `keys` with `more` added at the end, each record once. */
export function merge(keys: ItemKey[], more: ItemKey[]): ItemKey[] {
  const seen = new Set(keys)
  const out = [...keys]
  for (const k of more) {
    if (seen.has(k)) continue
    seen.add(k)
    out.push(k)
  }
  return out
}

/** The pack as it will be once Ask opens: what is in it, then what is ticked on the page. */
export function pending(b: Basket): ItemKey[] {
  return Object.values(b.offered).reduce(merge, b.keys)
}

export function offer(b: Basket, source: string, keys: ItemKey[]): Basket {
  const { [source]: was = [], ...rest } = b.offered
  if (was.length === keys.length && was.every((k, i) => k === keys[i])) return b
  return { ...b, offered: keys.length ? { ...rest, [source]: keys } : rest }
}

/** The ticked records join the pack; the page keeps its ticks. */
export function take(b: Basket): Basket {
  const keys = pending(b)
  return keys.length === b.keys.length ? b : { ...b, keys }
}

let state = EMPTY
const listeners = new Set<() => void>()
const set = (next: Basket) => {
  if (next === state) return
  state = next
  for (const l of listeners) l()
}

export const basket = {
  get: () => state,
  offer: (source: string, keys: ItemKey[]) => set(offer(state, source, keys)),
  take: () => set(take(state)),
  setKeys: (update: (keys: ItemKey[]) => ItemKey[]) => set({ ...state, keys: update(state.keys) }),
  setQuestion: (question: string) => set({ ...state, question }),
  /** Back to empty. */
  reset: () => set(EMPTY),
}

export function useBasket(): Basket {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => state,
  )
}
