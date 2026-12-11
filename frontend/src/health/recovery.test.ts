import { describe, expect, it } from 'vitest'
import type { HealthEntry } from '../types'
import { ongoingSymptoms, recoveredAfter } from './recovery'

let n = 0
const entry = (date: string, kind: HealthEntry['kind'], title: string, personId = 'p1'): HealthEntry => ({
  id: `e${++n}`,
  personId,
  date,
  time: '',
  kind,
  title,
  body: '',
  source: '',
  bodyPart: '',
  side: '',
  severity: null,
  tags: [],
  value: null,
  value2: null,
  unit: '',
  analyte: '',
  refLow: null,
  refHigh: null,
  flag: '',
  valueText: '',
  conditions: [],
  details: {},
  createdAt: `${date}T00:00:${String(n).padStart(2, '0')}Z`,
})

describe('ongoingSymptoms', () => {
  it('lists recent symptoms with the day each run began, newest first', () => {
    const log = [
      entry('2026-12-01', 'symptom', 'Cough'),
      entry('2026-12-04', 'symptom', 'cough'),
      entry('2026-12-06', 'symptom', 'Headache'),
      entry('2026-12-05', 'measurement', 'Cough'),
    ]
    expect(ongoingSymptoms(log, '2026-12-11').map((o) => [o.last.title, o.since])).toEqual([
      ['Headache', '2026-12-06'],
      ['cough', '2026-12-01'],
    ])
  })

  it('drops a symptom once it has a recovery, until it comes back', () => {
    const log = [entry('2026-12-01', 'symptom', 'Cough'), entry('2026-12-05', 'recovery', 'кашель')]
    expect(ongoingSymptoms(log, '2026-12-11')).toEqual([])
    const again = [...log, entry('2026-12-09', 'symptom', 'Cough')]
    expect(ongoingSymptoms(again, '2026-12-11').map((o) => o.since)).toEqual(['2026-12-09'])
  })

  it('forgets a symptom not recorded for a month and starts a new run after such a gap', () => {
    expect(ongoingSymptoms([entry('2026-11-01', 'symptom', 'Cough')], '2026-12-11')).toEqual([])
    const log = [entry('2026-09-01', 'symptom', 'Cough'), entry('2026-12-10', 'symptom', 'Cough')]
    expect(ongoingSymptoms(log, '2026-12-11').map((o) => o.since)).toEqual(['2026-12-10'])
  })

  it('keeps people apart and skips what is a moment, not a course', () => {
    const log = [
      entry('2026-12-01', 'symptom', 'Cough', 'p1'),
      entry('2026-12-02', 'symptom', 'Cough', 'p2'),
      entry('2026-12-03', 'recovery', 'Cough', 'p1'),
      entry('2026-12-04', 'symptom', 'Stool', 'p2'),
    ]
    expect(ongoingSymptoms(log, '2026-12-11').map((o) => o.last.personId)).toEqual(['p2'])
  })
})

describe('recoveredAfter', () => {
  it('counts the days from the start of the run the recovery ends', () => {
    const first = entry('2026-11-01', 'symptom', 'Cough')
    const gone = entry('2026-11-03', 'recovery', 'Cough')
    const back = entry('2026-12-01', 'symptom', 'Cough')
    const worse = entry('2026-12-04', 'symptom', 'Cough')
    const well = entry('2026-12-07', 'recovery', 'Cough')
    const log = [first, gone, back, worse, well]
    expect(recoveredAfter(gone, log)).toBe(2)
    expect(recoveredAfter(well, log)).toBe(6)
  })

  it('is null without a symptom to end', () => {
    const alone = entry('2026-12-07', 'recovery', 'Flu')
    const twice = entry('2026-12-08', 'recovery', 'Flu')
    expect(recoveredAfter(alone, [alone, twice])).toBeNull()
    expect(recoveredAfter(twice, [alone, twice])).toBeNull()
  })
})
