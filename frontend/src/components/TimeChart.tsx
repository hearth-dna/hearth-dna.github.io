import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react'
import type { Pt, Reference } from '../charts/reference'
import { niceTicks, type Panel, type Point } from '../charts/series'
import { isZoomed, panWindow, pointsInView, type TimeWindow, zoomWindow } from '../charts/zoom'
import { formatValue } from '../health/log'
import { useI18n, useT } from '../i18n/context'

const HEIGHT = 190
const M = { top: 10, bottom: 24, left: 46 }
const LABEL_GAP = 14

export interface ChartSeries {
  personId: string
  name: string
  /** CSS colour (a --series-N token). */
  colour: string
}

/** Date ticks at day or month boundaries, about six across the domain. */
function dateTicks(from: number, to: number): number[] {
  const days = (to - from) / 86_400_000
  const out: number[] = []
  if (days <= 62) {
    const step = Math.max(1, Math.ceil(days / 6))
    const d = new Date(from)
    d.setHours(0, 0, 0, 0)
    for (d.setDate(d.getDate() + 1); d.getTime() <= to; d.setDate(d.getDate() + step)) out.push(d.getTime())
  } else {
    const step = Math.max(1, Math.ceil(days / 30.4 / 6))
    const d = new Date(from)
    d.setHours(0, 0, 0, 0)
    d.setDate(1)
    for (d.setMonth(d.getMonth() + 1); d.getTime() <= to; d.setMonth(d.getMonth() + step))
      out.push(d.getTime())
  }
  return out
}

/**
 * One metric over time, one line per person, on the page's shared time domain. Hand-drawn SVG:
 * 2px lines, 8px markers with a surface ring, a ring around out-of-range readings, the printed
 * reference range as a band when every reading shares it, direct labels at the line ends for up
 * to four people, a crosshair tooltip (pointer or arrow keys), and a table view of the same data.
 *
 * `domain` is the part of `full` in view. Zooming asks for another through `onView`: pinch or
 * Ctrl+wheel around the pointer, + and − on the keyboard; a mouse drag, a two-finger drag or a
 * sideways wheel moves it; a double click or 0 shows everything again.
 */
export function TimeChart({
  panel,
  series,
  title,
  domain,
  full,
  onView,
  reference,
  note,
  percentile,
  tools,
}: {
  panel: Panel
  series: ChartSeries[]
  title: string
  domain: TimeWindow
  /** The whole time range `domain` is a part of. */
  full: TimeWindow
  onView: (view: TimeWindow) => void
  /** Reference curves or ranges for one person, drawn under the readings. */
  reference?: Reference | null
  /** One line under the title: what the reference is, or why there is none. */
  note?: string
  /** A reading's growth percentile, for the tooltip. */
  percentile?: (personId: string, p: Point) => number | null
  /** Controls next to the chart/table switch (the reference person picker). */
  tools?: ReactNode
}) {
  const t = useT()
  const { lang } = useI18n()
  const box = useRef<HTMLDivElement>(null)
  const plot = useRef<HTMLDivElement>(null)
  /** Where each pressed pointer is (clientX), for dragging and pinching. */
  const pointers = useRef(new Map<number, number>())
  const [width, setWidth] = useState(640)
  const [picked, setHover] = useState<number | null>(null)
  const [table, setTable] = useState(false)

  useEffect(() => {
    const el = box.current
    if (!el) return
    const ro = new ResizeObserver(([e]) => setWidth(Math.max(280, e.contentRect.width)))
    ro.observe(el)
    return () => ro.disconnect()
  }, [])

  const byPerson = new Map(series.map((s) => [s.personId, s]))
  const lines = panel.series.filter((s) => byPerson.has(s.personId))
  const labelled = lines.length <= 4
  const right = labelled ? 96 : 12
  const [x0, x1] = domain
  // A reading picked before the window moved off it is no longer picked.
  const hover = picked !== null && picked >= x0 && picked <= x1 ? picked : null
  const values = lines.flatMap((s) => pointsInView(s.points, domain).map((p) => p.value))
  const bandValues = [panel.band?.low, panel.band?.high].filter((v): v is number => v != null)
  const refPoints: Pt[] = reference
    ? [
        ...reference.bands.flatMap((b) => [...b.lower, ...b.upper]),
        ...reference.lines.flatMap((l) => l.points),
      ]
    : []
  const refValues = refPoints.filter(([at]) => at >= x0 && at <= x1).map(([, v]) => v)
  let lo = Math.min(...values, ...bandValues, ...refValues)
  let hi = Math.max(...values, ...bandValues, ...refValues)
  const pad = hi > lo ? (hi - lo) * 0.08 : Math.abs(hi) * 0.1 || 1
  lo -= pad
  hi += pad
  const w = width - M.left - right
  const h = HEIGHT - M.top - M.bottom
  const x = (v: number) => M.left + (x1 > x0 ? ((v - x0) / (x1 - x0)) * w : w / 2)
  const y = (v: number) => M.top + h - ((v - lo) / (hi - lo)) * h
  const yTicks = niceTicks(lo, hi, 4).filter((v) => v >= lo && v <= hi)
  const xTicks = dateTicks(x0, x1)
  const long = x1 - x0 > 400 * 86_400_000
  const fmtTick = new Intl.DateTimeFormat(
    lang,
    long ? { month: 'short', year: '2-digit' } : { day: 'numeric', month: 'short' },
  )
  const fmtDate = new Intl.DateTimeFormat(lang, { day: 'numeric', month: 'short', year: 'numeric' })
  const fmtNum = (v: number) => Number(v.toPrecision(4)).toLocaleString(lang)

  // Every distinct reading time, for the crosshair and the arrow keys.
  const times = useMemo(
    () => [...new Set(lines.flatMap((s) => s.points.map((p) => p.t)))].sort((a, b) => a - b),
    [lines],
  )
  const inView = times.filter((at) => at >= x0 && at <= x1)
  const nearest = (s: { points: Point[] }, at: number) =>
    s.points.reduce((a, b) => (Math.abs(b.t - at) < Math.abs(a.t - at) ? b : a))
  const snap = (at: number) =>
    inView.reduce((a, b) => (Math.abs(b - at) < Math.abs(a - at) ? b : a), inView[0])

  const timeAt = (clientX: number) => {
    const left = plot.current?.getBoundingClientRect().left ?? 0
    return x0 + ((clientX - left - M.left) / w) * (x1 - x0)
  }
  const zoomed = isZoomed(domain, full)
  const zoom = (factor: number, anchor?: number) => onView(zoomWindow(domain, full, factor, anchor))
  const panPx = (dx: number) => onView(panWindow(domain, full, (-dx / w) * (x1 - x0)))

  // React listens to the wheel passively, and zooming has to keep the page from scrolling.
  const wheel = useRef<(e: WheelEvent) => void>(() => {})
  wheel.current = (e) => {
    const sideways = Math.abs(e.deltaX) > Math.abs(e.deltaY)
    // A trackpad pinch arrives as a wheel with Ctrl held.
    if (e.ctrlKey || e.metaKey) zoom(Math.exp(e.deltaY * 0.01), timeAt(e.clientX))
    else if (sideways && zoomed) panPx(-e.deltaX)
    else return
    e.preventDefault()
  }
  // biome-ignore lint/correctness/useExhaustiveDependencies: the plot is replaced by the table and back
  useEffect(() => {
    const el = plot.current
    if (!el) return
    const on = (e: WheelEvent) => wheel.current(e)
    el.addEventListener('wheel', on, { passive: false })
    return () => el.removeEventListener('wheel', on)
  }, [table])

  // Direct labels where each line ends in the plot (its last reading, or where it runs off the
  // right edge), nudged apart so they never overlap. A line with nothing in view has none.
  const labels = labelled
    ? lines
        .flatMap((s) => {
          const i = s.points.findLastIndex((p) => p.t <= x1)
          const last = s.points[i]
          const next = s.points[i + 1]
          if (!last || (last.t < x0 && !next)) return []
          const end = next
            ? last.value + ((next.value - last.value) * (x1 - last.t)) / (next.t - last.t)
            : last.value
          return [{ s, y: Math.min(M.top + h, Math.max(M.top, y(end))) }]
        })
        .sort((a, b) => a.y - b.y)
        .reduce<{ s: (typeof lines)[number]; y: number }[]>((out, l) => {
          const prev = out[out.length - 1]
          out.push({ ...l, y: prev && l.y - prev.y < LABEL_GAP ? prev.y + LABEL_GAP : l.y })
          return out
        }, [])
    : []

  // As printed; a pair (blood pressure) shows the half this panel draws.
  const printed = (p: Point) =>
    panel.source.kind === 'derived' || p.entry.value2 !== null
      ? `${fmtNum(p.value)} ${panel.unit}`
      : formatValue(p.entry) || `${fmtNum(p.value)} ${panel.unit}`
  const converted = (p: Point) =>
    panel.source.kind !== 'derived' && p.entry.unit && p.entry.unit !== panel.unit && p.entry.value2 === null
      ? ` = ${fmtNum(p.value)} ${panel.unit}`
      : ''

  const spoken = (at: number) =>
    [
      fmtDate.format(at),
      ...lines.map((s) => {
        const p = nearest(s, at)
        return `${byPerson.get(s.personId)?.name}: ${printed(p)}${p.entry.flag ? ` ${t(p.entry.flag === 'H' ? 'charts.high' : 'charts.low')}` : ''}`
      }),
    ].join(', ')

  return (
    <div className="card chart" ref={box}>
      <div className="row" style={{ alignItems: 'baseline' }}>
        <h3 className="m-0 me-auto">
          {title} {panel.unit && <span className="muted">· {panel.unit}</span>}
        </h3>
        {tools}
        <button type="button" className="small" onClick={() => setTable(!table)}>
          {table ? t('charts.showChart') : t('charts.showTable')}
        </button>
      </div>
      {note && <p className="muted chart-note">{note}</p>}
      {lines.length > 1 && (
        <div className="legend">
          {lines.map((s) => (
            <span key={s.personId}>
              <span className="swatch" style={{ background: byPerson.get(s.personId)?.colour }} />
              {byPerson.get(s.personId)?.name}
            </span>
          ))}
        </div>
      )}
      {table ? (
        <div className="tablewrap">
          <table className="healthtable">
            <thead>
              <tr>
                <th>{t('healthLog.date')}</th>
                {lines.map((s) => (
                  <th key={s.personId}>{byPerson.get(s.personId)?.name}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {times.map((at) => (
                <tr key={at}>
                  <td className="nowrap">{fmtDate.format(at)}</td>
                  {lines.map((s) => {
                    const p = s.points.find((q) => q.t === at)
                    return (
                      <td key={s.personId}>
                        {p ? printed(p) : ''}
                        {p?.entry.flag && ` ${p.entry.flag === 'H' ? '↑' : '↓'}`}
                      </td>
                    )
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <>
          <div
            // A slider over the readings: arrow keys move the crosshair and the value is read out.
            role="slider"
            ref={plot}
            className={zoomed ? 'plot zoomed' : 'plot'}
            aria-label={t('charts.aria', { title, n: inView.length })}
            aria-valuemin={0}
            aria-valuemax={Math.max(0, inView.length - 1)}
            aria-valuenow={hover === null ? 0 : inView.indexOf(hover)}
            aria-valuetext={hover === null ? t('charts.ariaHint') : spoken(hover)}
            tabIndex={0}
            onPointerDown={(e) => {
              if (e.pointerType === 'mouse' && e.button !== 0) return
              e.currentTarget.setPointerCapture(e.pointerId)
              pointers.current.set(e.pointerId, e.clientX)
            }}
            onPointerMove={(e) => {
              const down = pointers.current
              const was = down.get(e.pointerId)
              if (was === undefined || (down.size === 1 && e.pointerType === 'touch')) {
                // No button held, or one finger: the crosshair follows.
                setHover(inView.length ? snap(timeAt(e.clientX)) : null)
                return
              }
              const before = [...down.values()]
              down.set(e.pointerId, e.clientX)
              const after = [...down.values()]
              const mid = (xs: number[]) => xs.reduce((a, b) => a + b, 0) / xs.length
              const spread = (xs: number[]) => Math.max(...xs) - Math.min(...xs)
              setHover(null)
              // Two fingers: the time under them stays under them as they spread and move.
              const pinched =
                down.size > 1 && spread(before) > 0 && spread(after) > 0
                  ? zoomWindow(domain, full, spread(before) / spread(after), timeAt(mid(before)))
                  : domain
              const dt = ((mid(before) - mid(after)) / w) * (pinched[1] - pinched[0])
              onView(panWindow(pinched, full, dt))
            }}
            onPointerUp={(e) => pointers.current.delete(e.pointerId)}
            onPointerCancel={(e) => pointers.current.delete(e.pointerId)}
            onPointerLeave={() => setHover(null)}
            onBlur={() => setHover(null)}
            onDoubleClick={() => onView(full)}
            onKeyDown={(e) => {
              if (e.key === '+' || e.key === '=') return zoom(0.5, hover ?? undefined)
              if (e.key === '-') return zoom(2, hover ?? undefined)
              if (e.key === '0') return onView(full)
              if (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return
              e.preventDefault()
              const i = hover === null ? (e.key === 'ArrowLeft' ? inView.length : -1) : inView.indexOf(hover)
              setHover(
                inView[Math.min(inView.length - 1, Math.max(0, i + (e.key === 'ArrowLeft' ? -1 : 1)))] ??
                  null,
              )
            }}
          >
            <svg height={HEIGHT} viewBox={`0 0 ${width} ${HEIGHT}`} aria-hidden="true">
              <clipPath id={`clip-${panel.key}`}>
                <rect x={M.left} y={M.top} width={w} height={h} />
              </clipPath>
              {reference && (
                <g className="ref">
                  <g clipPath={`url(#clip-${panel.key})`}>
                    {reference.bands.map((b, i) => (
                      <path
                        // biome-ignore lint/suspicious/noArrayIndexKey: bands keep their order
                        key={i}
                        className={`ref-band${i === 1 && reference.kind === 'growth' ? ' strong' : ''}`}
                        d={`M${[...b.upper, ...[...b.lower].reverse()].map(([at, v]) => `${x(at)},${y(v)}`).join('L')}Z`}
                      />
                    ))}
                    {reference.lines.map((l) => (
                      <polyline
                        key={l.label + l.points[0][0]}
                        className="ref-line"
                        fill="none"
                        points={l.points.map(([at, v]) => `${x(at)},${y(v)}`).join(' ')}
                      />
                    ))}
                  </g>
                  {[
                    ...reference.bands.flatMap((b) =>
                      b.labels
                        ? [
                            { text: b.labels[0], at: b.lower.at(-1) },
                            { text: b.labels[1], at: b.upper.at(-1) },
                          ]
                        : [],
                    ),
                    ...reference.lines.map((l) => ({
                      text: t(`charts.ref.${l.label}`),
                      at: l.points.at(-1),
                    })),
                  ]
                    .filter((l): l is { text: string; at: Pt } => !!l.at && l.at[1] >= lo && l.at[1] <= hi)
                    // Where curves run close together, keep only labels that do not overlap.
                    .sort((a, b) => y(a.at[1]) - y(b.at[1]))
                    .filter((l, i, all) =>
                      all.slice(0, i).every((k) => Math.abs(y(k.at[1]) - y(l.at[1])) >= 10),
                    )
                    .map((l) => (
                      <text
                        key={l.text + l.at[0]}
                        className="label ref-label"
                        x={Math.min(x(l.at[0]), M.left + w) - 3}
                        y={y(l.at[1]) - 3}
                        textAnchor="end"
                      >
                        {l.text}
                      </text>
                    ))}
                </g>
              )}
              {panel.band && (
                <rect
                  className="band"
                  x={M.left}
                  width={w}
                  y={y(Math.min(hi, panel.band.high ?? hi))}
                  height={y(Math.max(lo, panel.band.low ?? lo)) - y(Math.min(hi, panel.band.high ?? hi))}
                />
              )}
              <g className="grid axis">
                {yTicks.map((v) => (
                  <g key={v}>
                    <line x1={M.left} x2={M.left + w} y1={y(v)} y2={y(v)} />
                    <text x={M.left - 6} y={y(v) + 4} textAnchor="end">
                      {fmtNum(v)}
                    </text>
                  </g>
                ))}
                {xTicks.map((v) => (
                  <text key={v} x={x(v)} y={HEIGHT - 6} textAnchor="middle">
                    {fmtTick.format(v)}
                  </text>
                ))}
              </g>
              {hover !== null && (
                <line className="cross" x1={x(hover)} x2={x(hover)} y1={M.top} y2={M.top + h} />
              )}
              {lines.map((s) => {
                const colour = byPerson.get(s.personId)?.colour
                return (
                  <g key={s.personId}>
                    {s.points.length > 1 && (
                      <polyline
                        clipPath={`url(#clip-${panel.key})`}
                        fill="none"
                        stroke={colour}
                        strokeWidth={2}
                        strokeLinejoin="round"
                        strokeLinecap="round"
                        points={s.points.map((p) => `${x(p.t)},${y(p.value)}`).join(' ')}
                      />
                    )}
                    {s.points
                      .filter((p) => p.t >= x0 && p.t <= x1)
                      .map((p) => (
                        <g key={p.entry.id + p.value}>
                          {p.entry.flag && (
                            <circle
                              cx={x(p.t)}
                              cy={y(p.value)}
                              r={7.5}
                              fill="none"
                              stroke="var(--fg)"
                              strokeWidth={1.5}
                            />
                          )}
                          <circle
                            cx={x(p.t)}
                            cy={y(p.value)}
                            r={hover === p.t ? 5.5 : 4}
                            fill={colour}
                            stroke="var(--card)"
                            strokeWidth={2}
                          />
                        </g>
                      ))}
                  </g>
                )
              })}
              {labels.map((l) => (
                <text key={l.s.personId} className="label person" x={M.left + w + 10} y={l.y + 4}>
                  {byPerson.get(l.s.personId)?.name}
                </text>
              ))}
            </svg>
          </div>
          {hover !== null && (
            <div
              className="tip"
              // Right of the crosshair in the left half, left of it in the right half: never off the card.
              style={
                x(hover) < width / 2
                  ? { left: x(hover) + 12, top: 48 }
                  : { right: width - x(hover) + 12, top: 48 }
              }
            >
              <div className="muted">{fmtDate.format(hover)}</div>
              {lines.map((s) => {
                const p = nearest(s, hover)
                return (
                  <div key={s.personId}>
                    <span className="swatch" style={{ background: byPerson.get(s.personId)?.colour }} />
                    {lines.length > 1 && `${byPerson.get(s.personId)?.name}: `}
                    {printed(p)}
                    {converted(p)}
                    {p.entry.flag && ` ${p.entry.flag === 'H' ? '↑' : '↓'}`}
                    {(() => {
                      const pc = percentile?.(s.personId, p)
                      return pc == null ? null : (
                        <span className="muted"> · {t('charts.percentile', { n: Math.round(pc) })}</span>
                      )
                    })()}
                    {p.t !== hover && <span className="muted"> ({fmtDate.format(p.t)})</span>}
                  </div>
                )
              })}
            </div>
          )}
        </>
      )}
    </div>
  )
}
