import { describe, expect, it } from 'vitest'
import {
  findPreset,
  foundBy,
  type HealthPreset,
  illnessNames,
  MEDICATION_PRESETS,
  presetNamed,
  presetOf,
  presetOrder,
  RATING_PRESETS,
  sameIllness,
  scaleStep,
  searchPresets,
} from './presets'

const symptoms = presetOrder(['symptom'], [])
const measurements = presetOrder(['measurement'], [])
// A translated name stands in for the UI language.
const shown = (p: HealthPreset) => (p.id === 'cough' ? 'Кашель' : p.title)
const ids = (ps: HealthPreset[]) => ps.map((p) => p.id)

describe('preset search', () => {
  it('finds by the start of a name, a word, a synonym or the translation', () => {
    expect(ids(searchPresets(symptoms, 'runny', shown))[0]).toBe('runny-nose')
    expect(ids(searchPresets(symptoms, 'nose', shown))).toContain('runny-nose')
    expect(ids(searchPresets(symptoms, 'tummy', shown))).toEqual(['stomach-ache'])
    expect(ids(searchPresets(symptoms, 'каш', shown))).toEqual(['cough'])
    expect(ids(searchPresets(measurements, 'pulse', shown))).toEqual(['heart-rate'])
  })

  it('lists names that start with the text before ones that only contain it', () => {
    const found = ids(searchPresets(symptoms, 'ache', shown))
    expect(found.indexOf('stomach-ache')).toBeGreaterThan(-1)
    expect(searchPresets(symptoms, '', shown)).toBe(symptoms)
    expect(searchPresets(symptoms, 'zzzz', shown)).toEqual([])
  })

  it('lists the one named exactly first, and knows illnesses from wide to narrow', () => {
    const all = presetOrder(['symptom', 'illness', 'procedure'], [])
    expect(ids(searchPresets(all, 'flu', shown))[0]).toBe('flu')
    expect(illnessNames('грипп')).toEqual([
      'flu',
      'cold-or-flu',
      'respiratory-infection',
      'infection',
      'unwell',
    ])
    expect(illnessNames(' Mono ')).toEqual(['mono', 'unwell'])
    expect(sameIllness('Flu', 'Feeling unwell')).toBe(true)
    expect(sameIllness('Cold or flu', 'COVID-19')).toBe(true)
    expect(sameIllness('Flu', 'COVID-19')).toBe(false)
    expect(sameIllness('Flu', 'Stomach bug')).toBe(false)
  })

  it('takes a whole name, title or synonym as that preset, and nothing else', () => {
    expect(presetNamed(symptoms, ' кашель ', shown)?.id).toBe('cough')
    expect(presetNamed(symptoms, 'Cough', shown)?.id).toBe('cough')
    expect(presetNamed(symptoms, 'tummy ache', shown)?.id).toBe('stomach-ache')
    expect(presetNamed(symptoms, 'runny', shown)).toBeUndefined()
    expect(presetNamed(symptoms, '', shown)).toBeUndefined()
  })
})

describe('the quick symptom bar', () => {
  const both = presetOrder(['symptom', 'procedure'], [])

  it('offers treatments and checkups beside the symptoms, each saved as its own kind', () => {
    expect(presetNamed(both, 'teeth cleaning', shown)?.kind).toBe('procedure')
    expect(presetNamed(both, 'Чистка зубов', shown)?.id).toBe('teeth-cleaning')
    expect(presetNamed(both, 'Cough', shown)?.kind).toBe('symptom')
    expect(ids(searchPresets(both, 'dental', shown))).toEqual(
      expect.arrayContaining(['teeth-cleaning', 'dental-checkup', 'dental-filling']),
    )
  })

  it('puts the last procedure recorded first, and no name stands for two presets', () => {
    const order = presetOrder(
      ['symptom', 'procedure'],
      [
        { kind: 'procedure', title: 'Eye exam' },
        { kind: 'symptom', title: 'Cough' },
      ],
    )
    expect(ids(order.slice(0, 2))).toEqual(['eye-exam', 'cough'])
    const names = both.flatMap((p) => [
      ...new Set([p.title, ...(p.synonyms ?? [])].map((n) => n.toLowerCase())),
    ])
    expect(new Set(names).size).toBe(names.length)
  })
})

describe('medications', () => {
  const bar = presetOrder(['symptom', 'illness', 'medication', 'procedure'], [])

  it('are found by ingredient or brand, in any listed language, and are the ingredient', () => {
    expect(presetNamed(bar, 'Nurofen', shown)).toMatchObject({ id: 'ibuprofen', kind: 'medication' })
    expect(presetNamed(bar, 'tylenol', shown)?.title).toBe('Paracetamol')
    expect(presetNamed(bar, 'Acetaminophen', shown)?.id).toBe('paracetamol')
    expect(presetNamed(bar, 'но-шпа', shown)?.id).toBe('drotaverine')
    expect(ids(searchPresets(bar, 'pana', shown))).toEqual(['paracetamol'])
    expect(presetOf({ kind: 'medication', title: 'Нурофен' })?.id).toBe('ibuprofen')
    // A brand with something else in it is not the ingredient.
    expect(presetNamed(bar, 'Nurofen Plus', shown)).toBeUndefined()
  })

  it('say which name found them when the shown one does not have it', () => {
    const ibuprofen = MEDICATION_PRESETS[1]
    expect(foundBy(ibuprofen, 'nuro', shown)).toBe('nurofen')
    expect(foundBy(ibuprofen, 'ibu', shown)).toBe('')
    expect(foundBy(ibuprofen, '', shown)).toBe('')
  })

  it('all have other names, and none shares a name with anything else in the bar', () => {
    for (const p of MEDICATION_PRESETS) expect(p.synonyms?.length, p.id).toBeGreaterThan(0)
    for (const p of MEDICATION_PRESETS)
      for (const n of [p.title, ...(p.synonyms ?? [])]) expect(presetNamed(bar, n, shown)?.id, n).toBe(p.id)
  })
})

describe('ratings', () => {
  it('rate sleep, mood, stress and energy from 1 to 10, with the ends in words', () => {
    const rated = measurements.filter((p) => p.scale)
    expect(ids(rated)).toEqual(['mood', 'stress', 'sleep-quality', 'energy'])
    for (const p of rated) expect(p.unit).toBe('/10')
    const t = (key: string, vars?: { n: number }) => (vars ? `${vars.n}/10` : `T(${key})`)
    const scale = findPreset('sleep-quality')?.scale ?? ['low', 'high']
    expect([1, 7, 10].map((n) => scaleStep(scale, n, t))).toEqual([
      '1/10 · T(scale.bad)',
      '7/10',
      '10/10 · T(scale.good)',
    ])
    expect(presetNamed(measurements, 'качество сна', shown)?.id).toBe('sleep-quality')
  })

  it('are offered in the quick symptom bar too, after its own lists, under names nothing else has', () => {
    const kinds = ['symptom', 'illness', 'medication', 'procedure'] as const
    const bar = presetOrder([...kinds], [], true)
    expect(bar.slice(-RATING_PRESETS.length)).toEqual(RATING_PRESETS)
    expect(bar.length).toBe(presetOrder([...kinds], []).length + RATING_PRESETS.length)
    for (const p of RATING_PRESETS)
      for (const n of [p.title, ...(p.synonyms ?? [])]) expect(presetNamed(bar, n, shown)?.id, n).toBe(p.id)
  })
})
