import type { HealthEntry } from '../types'
import { daysBefore, when } from './log'
import { illnessNames, presetOf, sameIllness, symptomKey } from './presets'

/**
 * What a person is going through and when it ended, read off the log. A symptom runs from its
 * first entry; an illness runs from its first entry too, under whatever name it has by now
 * ("Feeling unwell", then "Flu": one illness, `sameIllness`), and the symptoms that began during
 * it are its symptoms. A `recovery` entry is the day one of them was over, titled with what it
 * ends; the recovery from an illness ends its symptoms with it. Nothing links these entries but
 * the person, the names and the dates, so the log stays a plain list that reads the same in an
 * export. Pure.
 */

/** With no new entry for this many days a symptom or illness is no longer offered as ongoing, and starts anew. */
export const ONGOING_DAYS = 30

/** Presets that are one moment, not something that lasts: there is nothing to recover from. */
const MOMENTS = new Set(['stool', 'tooth-came-out'])

export interface Ongoing {
  /** Its latest entry; a recovery takes its person and title. */
  last: HealthEntry
  /** YYYY-MM-DD it began. */
  since: string
  /** An illness's symptoms: the ongoing ones that began during it. [] for a symptom. */
  symptoms: Ongoing[]
}

export interface Courses {
  /** Still going on: illnesses with their symptoms, and the symptoms of no illness; latest first. */
  ongoing: Ongoing[]
  /** By recovery id: how many days what it ended had lasted. Absent when it ended nothing on record. */
  lasted: Map<string, number>
}

interface Run {
  since: string
  last: HealthEntry
}

const oldestFirst = (a: HealthEntry, b: HealthEntry) =>
  when(a).localeCompare(when(b)) || a.createdAt.localeCompare(b.createdAt)

/** Whole days from one YYYY-MM-DD to a later one. */
const daysBetween = (from: string, to: string) =>
  Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000)

/** Whether the run had gone quiet by `date`: a later entry of it is a new run. */
const quiet = (r: Run, date: string) => r.last.date < daysBefore(date, ONGOING_DAYS)

/** The log walked oldest first, person by person: what is still open as of `today`, and how long each recovery's run had lasted. */
export function healthCourses(entries: HealthEntry[], today: string): Courses {
  const people = new Map<string, { symptoms: Map<string, Run>; illnesses: Run[] }>()
  const lasted = new Map<string, number>()
  for (const e of [...entries].sort(oldestFirst)) {
    const p = people.get(e.personId) ?? { symptoms: new Map<string, Run>(), illnesses: [] }
    people.set(e.personId, p)
    if (e.kind === 'symptom') {
      const key = symptomKey(e.title)
      if (MOMENTS.has(key)) continue
      const run = p.symptoms.get(key)
      if (run && !quiet(run, e.date)) run.last = e
      else p.symptoms.set(key, { since: e.date, last: e })
    } else if (e.kind === 'illness') {
      const run = p.illnesses.findLast((r) => !quiet(r, e.date) && sameIllness(e.title, r.last.title))
      if (run) run.last = e
      else p.illnesses.push({ since: e.date, last: e })
    } else if (e.kind === 'recovery') {
      const key = symptomKey(e.title)
      const symptom = p.symptoms.get(key)
      // A wider or narrower name ends the illness too ("Flu" for "Cold or flu"), but only a known
      // one: any other text ("Cough") would pass for a narrower name of "Feeling unwell".
      const known = !!presetOf({ kind: 'illness', title: e.title })
      const illness = symptom
        ? undefined
        : p.illnesses.findLast(
            (r) =>
              illnessNames(r.last.title).includes(illnessNames(e.title)[0]) ||
              (known && sameIllness(e.title, r.last.title)),
          )
      const run = symptom ?? illness
      if (!run) continue
      lasted.set(e.id, daysBetween(run.since, e.date))
      if (symptom) p.symptoms.delete(key)
      else {
        p.illnesses.splice(p.illnesses.indexOf(run), 1)
        for (const [k, s] of p.symptoms) if (s.since >= run.since) p.symptoms.delete(k)
      }
    }
  }
  const ongoing: Ongoing[] = []
  for (const p of people.values()) {
    const illnesses = p.illnesses
      .filter((r) => !quiet(r, today))
      .map((r) => ({ ...r, symptoms: [] as Ongoing[] }))
    for (const s of p.symptoms.values()) {
      if (quiet(s, today)) continue
      const item = { ...s, symptoms: [] }
      // The illness it began during; the one that started last when two overlap.
      const of = illnesses.filter((i) => s.since >= i.since).sort((a, b) => b.since.localeCompare(a.since))[0]
      ;(of ? of.symptoms : ongoing).push(item)
    }
    ongoing.push(...illnesses)
  }
  const latestFirst = (a: Ongoing, b: Ongoing) => oldestFirst(b.last, a.last)
  for (const o of ongoing) o.symptoms.sort(latestFirst)
  return { ongoing: ongoing.sort(latestFirst), lasted }
}
