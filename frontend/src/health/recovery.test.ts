import { describe, expect, it } from 'vitest'
import type { HealthEntry } from '../types'
import { healthCourses } from './recovery'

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

const ongoing = (log: HealthEntry[]) => healthCourses(log, '2026-12-11').ongoing
const lasted = (e: HealthEntry, log: HealthEntry[]) => healthCourses(log, '2026-12-11').lasted.get(e.id)

describe('ongoing symptoms', () => {
  it('lists recent symptoms with the day each run began, latest first', () => {
    const log = [
      entry('2026-12-01', 'symptom', 'Cough'),
      entry('2026-12-04', 'symptom', 'cough'),
      entry('2026-12-06', 'symptom', 'Headache'),
      entry('2026-12-05', 'measurement', 'Cough'),
    ]
    expect(ongoing(log).map((o) => [o.last.title, o.since])).toEqual([
      ['Headache', '2026-12-06'],
      ['cough', '2026-12-01'],
    ])
  })

  it('drops a symptom once it has a recovery, until it comes back', () => {
    const log = [entry('2026-12-01', 'symptom', 'Cough'), entry('2026-12-05', 'recovery', 'кашель')]
    expect(ongoing(log)).toEqual([])
    expect(ongoing([...log, entry('2026-12-09', 'symptom', 'Cough')]).map((o) => o.since)).toEqual([
      '2026-12-09',
    ])
  })

  it('forgets a symptom not recorded for a month and starts a new run after such a gap', () => {
    expect(ongoing([entry('2026-11-01', 'symptom', 'Cough')])).toEqual([])
    const log = [entry('2026-09-01', 'symptom', 'Cough'), entry('2026-12-10', 'symptom', 'Cough')]
    expect(ongoing(log).map((o) => o.since)).toEqual(['2026-12-10'])
  })

  it('keeps people apart and skips what is a moment, not a course', () => {
    const log = [
      entry('2026-12-01', 'symptom', 'Cough', 'p1'),
      entry('2026-12-02', 'symptom', 'Cough', 'p2'),
      entry('2026-12-03', 'recovery', 'Cough', 'p1'),
      entry('2026-12-04', 'symptom', 'Stool', 'p2'),
    ]
    expect(ongoing(log).map((o) => o.last.personId)).toEqual(['p2'])
  })
})

describe('illnesses', () => {
  const back = entry('2026-11-20', 'symptom', 'Back pain')
  const unwell = entry('2026-12-01', 'illness', 'Feeling unwell')
  const headache = entry('2026-12-01', 'symptom', 'Headache')
  const flu = entry('2026-12-03', 'illness', 'грипп')
  const nausea = entry('2026-12-04', 'symptom', 'Nausea')
  const log = [back, unwell, headache, flu, nausea]

  it('is one illness under the name it has by now, with the symptoms that began during it', () => {
    expect(ongoing(log).map((o) => [o.last.title, o.since, o.symptoms.map((s) => s.last.title)])).toEqual([
      ['грипп', '2026-12-01', ['Nausea', 'Headache']],
      ['Back pain', '2026-11-20', []],
    ])
  })

  it('keeps unrelated illnesses apart', () => {
    const two = [...log, entry('2026-12-05', 'illness', 'Urinary tract infection')]
    expect(ongoing(two).map((o) => o.last.title)).toEqual(['Urinary tract infection', 'грипп', 'Back pain'])
  })

  it('ends with its symptoms on a recovery under any of its names, wider or narrower', () => {
    for (const name of ['Flu', 'Cold or flu', 'Feeling unwell', 'influenza']) {
      const well = entry('2026-12-08', 'recovery', name)
      expect(
        ongoing([...log, well]).map((o) => o.last.title),
        name,
      ).toEqual(['Back pain'])
      expect(lasted(well, [...log, well]), name).toBe(7)
    }
  })

  it('is not ended by the recovery from a symptom or from another illness', () => {
    const cough = entry('2026-12-08', 'recovery', 'Cough')
    const other = entry('2026-12-08', 'recovery', 'Food poisoning')
    const one = entry('2026-12-08', 'recovery', 'Headache')
    expect(ongoing([...log, cough, other]).map((o) => o.last.title)).toEqual(['грипп', 'Back pain'])
    expect(lasted(cough, [...log, cough])).toBeUndefined()
    expect(ongoing([...log, one])[0].symptoms.map((s) => s.last.title)).toEqual(['Nausea'])
  })

  it("goes by a name of the person's own too", () => {
    const mine = [unwell, entry('2026-12-02', 'illness', 'Mono'), entry('2026-12-09', 'recovery', 'mono')]
    expect(ongoing(mine)).toEqual([])
    expect(lasted(mine[2], mine)).toBe(8)
  })
})

describe('how long it lasted', () => {
  it('counts the days from the start of the run the recovery ends', () => {
    const first = entry('2026-11-01', 'symptom', 'Cough')
    const gone = entry('2026-11-03', 'recovery', 'Cough')
    const back = entry('2026-12-01', 'symptom', 'Cough')
    const worse = entry('2026-12-04', 'symptom', 'Cough')
    const well = entry('2026-12-07', 'recovery', 'Cough')
    const log = [first, gone, back, worse, well]
    expect(lasted(gone, log)).toBe(2)
    expect(lasted(well, log)).toBe(6)
  })

  it('is unknown without something to end', () => {
    const alone = entry('2026-12-07', 'recovery', 'Flu')
    const twice = entry('2026-12-08', 'recovery', 'Flu')
    expect(lasted(alone, [alone, twice])).toBeUndefined()
    expect(lasted(twice, [alone, twice])).toBeUndefined()
  })
})
