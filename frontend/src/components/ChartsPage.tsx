import { useEffect, useMemo, useState } from 'react'
import { useApp } from '../app/context'
import { basket, merge } from '../ask/basket'
import { healthKey } from '../ask/recommend'
import { hasReference, percentileOf, referenceFor } from '../charts/reference'
import { availableMetrics, buildPanels, colourSlot, type Metric, type MetricSource } from '../charts/series'
import { fitWindow, isZoomed, type TimeWindow, zoomWindow } from '../charts/zoom'
import { listFamilyHealthLog } from '../db/repo'
import { findPreset } from '../health/presets'
import { type Translate, useI18n, useT } from '../i18n/context'
import type { Kb } from '../kb/kb'
import type { HealthEntry } from '../types'
import { Icon } from './Icon'
import { TimeChart } from './TimeChart'

const DAY = 86_400_000
const RANGES = { '3m': 92 * DAY, '1y': 366 * DAY, '5y': 5 * 366 * DAY, all: null } as const
type Range = keyof typeof RANGES
const MAX_PEOPLE = 8
const STORE = 'hearth:charts'

interface Saved {
  people: string[]
  metrics: string[]
  range: Range
  /** Draw reference curves and ranges; absent in selections saved before the switch. */
  refs?: boolean
}

/** The last selection, a per-viewer convenience: ids only, never values. */
function loadSaved(): Saved | null {
  try {
    return JSON.parse(localStorage.getItem(STORE) ?? 'null') as Saved | null
  } catch {
    return null
  }
}

export function metricLabel(kb: Kb, s: MetricSource, t: Translate, lang: string): string {
  if (s.kind === 'lab') {
    const a = kb.analytes.find((x) => x.id === s.analyte)
    return a ? (a.names[lang] ?? a.names.en) : s.analyte
  }
  if (s.kind === 'preset') {
    const pair = findPreset(s.preset)?.pair
    const name = t(`preset.${s.preset}`)
    return pair && s.part !== undefined ? `${name} (${t(`preset.pair.${pair[s.part]}`)})` : name
  }
  if (s.kind === 'symptom') {
    const name = s.preset ? t(`preset.${s.preset}`) : s.title
    return `${name}: ${s.field === 'severity' ? t('healthLog.severity') : t(`detail.${s.field}`)}`
  }
  if (s.kind === 'derived') return t('charts.bmi')
  return s.title
}

/**
 * Charts: pick metrics and people, see each metric over time. One panel per metric (different
 * units never share an axis), one line per person in that person's fixed colour, all panels on
 * the same time range so they line up, and zoomed and moved together. Opened from a health-log entry it starts on that entry's
 * `metrics` for its `person`, over all time, and leaves the saved selection as it was.
 */
export function ChartsPage({ person, metrics: focus }: { person: string; metrics: string[] }) {
  const { db, kb, persons, go } = useApp()
  const t = useT()
  const { lang } = useI18n()
  const [entries, setEntries] = useState<HealthEntry[] | null>(null)
  const focused = focus.length > 0
  const [saved] = useState(loadSaved)
  const [people, setPeople] = useState<string[] | null>(
    // A link to someone since deleted shows everyone rather than no one.
    focused ? (persons.some((p) => p.id === person) ? [person] : null) : (saved?.people ?? null),
  )
  const [metrics, setMetrics] = useState<string[] | null>(focused ? focus : (saved?.metrics ?? null))
  const [range, setRange] = useState<Range>(focused ? 'all' : (saved?.range ?? 'all'))
  const [refs, setRefs] = useState(saved?.refs ?? true)
  /** Whose reference a panel with several people shows, by panel key. */
  const [refPerson, setRefPerson] = useState<Record<string, string>>({})
  const [query, setQuery] = useState('')
  /** The part of the time range every panel is zoomed to; null shows all of it. */
  const [zoom, setZoom] = useState<TimeWindow | null>(null)

  useEffect(() => {
    listFamilyHealthLog(db).then(setEntries)
  }, [db])

  const available = useMemo(
    () => (entries ? availableMetrics(kb, entries, persons) : []),
    [kb, entries, persons],
  )
  const withReadings = persons.filter((p) => available.some((m) => m.personIds.includes(p.id)))
  // Defaults, and a saved selection pruned of what no longer exists.
  const chosenPeople = (people ?? withReadings.map((p) => p.id))
    .filter((id) => withReadings.some((p) => p.id === id))
    .slice(0, MAX_PEOPLE)
  const chosenMetrics = (metrics ?? available.slice(0, 3).map((m) => m.key)).filter((k) =>
    available.some((m) => m.key === k),
  )

  const span = RANGES[range]
  const now = Date.now()
  const panels = entries
    ? buildPanels(
        kb,
        entries,
        {
          metrics: chosenMetrics,
          people: chosenPeople,
          from: span === null ? null : now - span,
          to: null,
        },
        persons,
      )
    : []
  // One time axis for every panel: the range, or for "all" the extent of what is shown.
  const ts = panels.flatMap((p) => p.series.flatMap((s) => s.points.map((x) => x.t)))
  const domain: [number, number] =
    span === null ? [Math.min(...ts) - DAY, Math.max(...ts) + DAY] : [now - span, now]
  // A window from before the selection changed is brought back inside what is shown now.
  const view = zoom && panels.length ? fitWindow(zoom, domain) : domain
  const zoomed = isZoomed(view, domain)
  const setView = (next: TimeWindow) => setZoom(isZoomed(next, domain) ? next : null)

  /** The readings drawn right now, newest first, go to Ask as records of the context pack. */
  const ask = () => {
    const points = panels
      .flatMap((p) => p.series.flatMap((s) => s.points))
      .filter((x) => x.t >= view[0] && x.t <= view[1])
      .sort((a, b) => b.t - a.t)
    basket.setKeys((keys) =>
      merge(
        keys,
        points.map((x) => healthKey(x.entry.personId, x.entry.id)),
      ),
    )
    go({ name: 'ask' })
  }

  const label = (m: Pick<Metric, 'source'>) => metricLabel(kb, m.source, t, lang)
  const series = chosenPeople.map((id) => ({
    personId: id,
    name: persons.find((p) => p.id === id)?.displayName ?? id,
    colour: `var(--series-${colourSlot(persons, id)})`,
  }))
  const toggle = (list: string[], id: string, on: boolean) =>
    on ? [...list, id] : list.filter((x) => x !== id)
  const save = (next: Partial<Saved>) => {
    const all = { people: chosenPeople, metrics: chosenMetrics, range, refs, ...next }
    setPeople(all.people)
    setMetrics(all.metrics)
    setRange(all.range)
    if (next.range) setZoom(null)
    setRefs(all.refs)
    if (focused) return
    try {
      localStorage.setItem(STORE, JSON.stringify(all))
    } catch {}
  }
  const q = query.trim().toLowerCase()
  const groups = (['lab', 'measurement', 'symptom', 'other'] as const)
    .map((g) => ({
      g,
      ms: available.filter((m) => m.group === g && (!q || label(m).toLowerCase().includes(q))),
    }))
    .filter((x) => x.ms.length)

  if (entries === null) return null
  if (!available.length)
    return (
      <div>
        <h1>{t('charts.title')}</h1>
        <p className="muted">{t('charts.empty')}</p>
      </div>
    )

  return (
    <div>
      <h1>{t('charts.title')}</h1>
      <p className="muted">{t('charts.intro')}</p>
      <div className="card">
        <div className="row" style={{ alignItems: 'flex-start', gap: '1.5rem' }}>
          <fieldset style={{ border: 0, padding: 0, margin: 0 }}>
            <legend className="muted">{t('charts.people')}</legend>
            {withReadings.map((p) => (
              <label key={p.id} style={{ display: 'block' }}>
                <input
                  type="checkbox"
                  checked={chosenPeople.includes(p.id)}
                  disabled={!chosenPeople.includes(p.id) && chosenPeople.length >= MAX_PEOPLE}
                  onChange={(e) => save({ people: toggle(chosenPeople, p.id, e.target.checked) })}
                />{' '}
                <span
                  className="swatch"
                  style={{ background: `var(--series-${colourSlot(persons, p.id)})` }}
                />
                {p.displayName}
              </label>
            ))}
          </fieldset>
          <fieldset style={{ border: 0, padding: 0, margin: 0, flex: 1, minWidth: '16rem' }}>
            <legend className="muted">{t('charts.metrics')}</legend>
            <input
              type="search"
              placeholder={t('charts.search')}
              aria-label={t('charts.search')}
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              style={{ width: '100%', marginBottom: '0.4rem' }}
            />
            <div className="metricpicker">
              {groups.map(({ g, ms }) => (
                <div key={g}>
                  <div className="muted">{t(`charts.group.${g}`)}</div>
                  {ms.map((m) => (
                    <label key={m.key}>
                      <input
                        type="checkbox"
                        checked={chosenMetrics.includes(m.key)}
                        onChange={(e) => save({ metrics: toggle(chosenMetrics, m.key, e.target.checked) })}
                      />{' '}
                      {label(m)} {m.unit && <span className="muted">({m.unit})</span>}{' '}
                      <span className="muted">· {t('charts.readings', { n: m.count })}</span>
                    </label>
                  ))}
                </div>
              ))}
            </div>
          </fieldset>
          <label className="check">
            <input type="checkbox" checked={refs} onChange={(e) => save({ refs: e.target.checked })} />
            <span>{t('charts.showReference')}</span>
          </label>
          <div className="field">
            <label htmlFor="charts-range">{t('charts.range')}</label>
            <div className="row inline">
              <select
                id="charts-range"
                value={range}
                onChange={(e) => save({ range: e.target.value as Range })}
              >
                {(Object.keys(RANGES) as Range[]).map((r) => (
                  <option key={r} value={r}>
                    {t(`charts.range.${r}`)}
                  </option>
                ))}
              </select>
              <div className="segmented">
                <button
                  type="button"
                  aria-label={t('charts.zoomOut')}
                  title={t('charts.zoomOut')}
                  disabled={!zoomed}
                  onClick={() => setView(zoomWindow(view, domain, 2))}
                >
                  −
                </button>
                <button
                  type="button"
                  aria-label={t('charts.zoomIn')}
                  title={t('charts.zoomIn')}
                  disabled={!panels.length || view[1] - view[0] <= DAY}
                  onClick={() => setView(zoomWindow(view, domain, 0.5))}
                >
                  +
                </button>
                <button type="button" disabled={!zoomed} onClick={() => setZoom(null)}>
                  {t('charts.zoomReset')}
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>
      {panels.length > 0 && (
        <div className="row mb-3">
          <button type="button" onClick={ask}>
            <Icon name="ai" size={18} />
            {t('charts.ask')}
          </button>
        </div>
      )}
      {panels.length === 0 ? (
        <p className="muted">{t('charts.nothingSelected')}</p>
      ) : (
        panels.map((p) => {
          const shown = series.filter((s) => p.series.some((x) => x.personId === s.personId))
          const withRef = refs && hasReference(kb, p.key)
          // Unless picked: the first child with growth curves, else anyone with a range, else the first.
          const refs_ = withRef
            ? shown.flatMap((s) => {
                const who = persons.find((x) => x.id === s.personId)
                return who ? [{ id: s.personId, who, ref: referenceFor(kb, p.key, who, view) }] : []
              })
            : []
          const rank = (r: (typeof refs_)[number]) =>
            r.ref.reference?.kind === 'growth' ? 0 : r.ref.reference ? 1 : r.ref.missing ? 2 : 3
          const pickedRef =
            refs_.find((r) => r.id === refPerson[p.key]) ?? [...refs_].sort((a, b) => rank(a) - rank(b))[0]
          const whoseId = pickedRef?.id
          const whose = pickedRef?.who
          const ref = pickedRef?.ref ?? null
          const note = !ref
            ? undefined
            : ref.missing
              ? t(`charts.refMissing.${ref.missing}`, { name: whose?.displayName ?? '' })
              : ref.reference
                ? t(ref.reference.kind === 'growth' ? 'charts.refGrowth' : 'charts.refRange', {
                    name: whose?.displayName ?? '',
                    label:
                      ref.reference.kind === 'range' && ref.reference.label
                        ? ` (${t(`charts.ref.${ref.reference.label}`)})`
                        : '',
                  })
                : undefined
          return (
            <TimeChart
              key={p.key}
              panel={p}
              title={label(p)}
              domain={view}
              full={domain}
              onView={setView}
              series={shown}
              reference={ref?.reference}
              note={note}
              percentile={(personId, pt) => {
                const person = persons.find((x) => x.id === personId)
                return refs && person ? percentileOf(kb, p.key, person, pt.t, pt.value) : null
              }}
              tools={
                withRef &&
                shown.length > 1 && (
                  <label className="field">
                    <span className="muted">{t('charts.referenceFor')}</span>
                    <select
                      value={whoseId}
                      onChange={(e) => setRefPerson({ ...refPerson, [p.key]: e.target.value })}
                    >
                      {shown.map((s) => (
                        <option key={s.personId} value={s.personId}>
                          {s.name}
                        </option>
                      ))}
                    </select>
                  </label>
                )
              }
            />
          )
        })
      )}
    </div>
  )
}
