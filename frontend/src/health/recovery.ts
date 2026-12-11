import type { HealthEntry } from '../types'
import { daysBefore, when } from './log'
import { symptomKey } from './presets'

/**
 * Recoveries: a `recovery` entry is the day a symptom was gone, titled with the symptom it ends.
 * Nothing links the two but the person and the name, so the log stays a plain list of dated
 * entries that reads the same in an export. Pure.
 */

/** A symptom with no new entry for this many days is no longer offered as ongoing, and starts anew. */
export const ONGOING_DAYS = 30

/** Presets that are one moment, not something that lasts: there is nothing to recover from. */
const MOMENTS = new Set(['stool', 'tooth-came-out'])

export interface Ongoing {
  /** The symptom's latest entry; a recovery takes its person and title. */
  last: HealthEntry
  /** YYYY-MM-DD the current run of it began. */
  since: string
}

const newestFirst = (a: HealthEntry, b: HealthEntry) =>
  when(b).localeCompare(when(a)) || b.createdAt.localeCompare(a.createdAt)

/** Each person's symptoms with their recoveries, every list newest first, latest-touched first. */
function courses(entries: HealthEntry[]): HealthEntry[][] {
  const by = new Map<string, HealthEntry[]>()
  for (const e of [...entries].sort(newestFirst)) {
    if (e.kind !== 'symptom' && e.kind !== 'recovery') continue
    const key = symptomKey(e.title)
    if (MOMENTS.has(key)) continue
    const id = `${e.personId} ${key}`
    by.set(id, [...(by.get(id) ?? []), e])
  }
  return [...by.values()]
}

/**
 * The day the run ending at `latest` began: back through the entries before it (newest first)
 * until a recovery or a gap of more than `ONGOING_DAYS`.
 */
function runStart(latest: HealthEntry, earlier: HealthEntry[]): string {
  let day = latest.date
  for (const e of earlier) {
    if (e.kind === 'recovery' || e.date < daysBefore(day, ONGOING_DAYS)) break
    day = e.date
  }
  return day
}

/**
 * Symptoms still going on as of `today`: recorded in the last `ONGOING_DAYS` with no recovery
 * since. The most recently recorded first.
 */
export function ongoingSymptoms(entries: HealthEntry[], today: string): Ongoing[] {
  const from = daysBefore(today, ONGOING_DAYS)
  return courses(entries).flatMap(([last, ...earlier]) =>
    last.kind === 'symptom' && last.date >= from ? [{ last, since: runStart(last, earlier) }] : [],
  )
}

/** Whole days from one YYYY-MM-DD to a later one. */
const daysBetween = (from: string, to: string) =>
  Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000)

/**
 * How many days the symptom had lasted when this recovery was recorded; null when the log has no
 * entry of that symptom before it (or the one before is itself a recovery).
 */
export function recoveredAfter(recovery: HealthEntry, entries: HealthEntry[]): number | null {
  const course = courses(entries).find((c) => c.includes(recovery))
  const [last, ...earlier] = course?.slice(course.indexOf(recovery) + 1) ?? []
  if (!last || last.kind === 'recovery') return null
  return daysBetween(runStart(last, earlier), recovery.date)
}
