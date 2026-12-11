import { useMemo, useState } from 'react'
import { useApp } from '../app/context'
import { addHealthEntry } from '../db/repo'
import { nowTime, today } from '../health/now'
import { entryTitle } from '../health/presets'
import { healthCourses, type Ongoing } from '../health/recovery'
import { useT } from '../i18n/context'
import type { HealthEntry, Person } from '../types'

/**
 * What is still going on (health/recovery.ts): each illness with the symptoms that began during
 * it, and the symptoms of no illness, each with a Recovered button that records the recovery as of
 * now. One click on the day it is over, no form; recovering from an illness ends its symptoms too.
 * Another day, one symptom of an illness, or something no longer listed goes through Add entry →
 * Recovery; a mistaken click is deleted from the log like any entry. Shows nothing when nothing is
 * ongoing.
 */
export function OngoingBar({
  entries,
  persons,
  onSaved,
}: {
  entries: HealthEntry[]
  /** Named beside each item when there is more than one. */
  persons: Person[]
  onSaved: () => void | Promise<void>
}) {
  const { db } = useApp()
  const t = useT()
  const [busy, setBusy] = useState(false)
  const ongoing = useMemo(() => healthCourses(entries, today()).ongoing, [entries])
  if (ongoing.length === 0) return null

  const recover = async ({ last }: Ongoing) => {
    setBusy(true)
    try {
      await addHealthEntry(db, {
        personId: last.personId,
        date: today(),
        time: nowTime(),
        kind: 'recovery',
        title: last.title,
        body: '',
      })
      await onSaved()
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="row ongoing">
      <span className="muted">{t('recovery.ongoing')}</span>
      {ongoing.map((o) => (
        <span key={o.last.id} className={`ongoing-item kind-${o.last.kind}`}>
          <span className="ongoing-name">
            {persons.length > 1 && `${persons.find((p) => p.id === o.last.personId)?.displayName ?? ''}: `}
            {entryTitle(o.last, t)}
          </span>
          <span className="muted">
            {t('recovery.since', { date: o.since })}
            {o.symptoms.length > 0 && ` · ${o.symptoms.map((s) => entryTitle(s.last, t)).join(', ')}`}
          </span>
          <button type="button" className="small" disabled={busy} onClick={() => recover(o)}>
            {t('recovery.recovered')}
          </button>
        </span>
      ))}
    </div>
  )
}
