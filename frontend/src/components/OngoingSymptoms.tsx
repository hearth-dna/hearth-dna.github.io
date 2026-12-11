import { useMemo, useState } from 'react'
import { useApp } from '../app/context'
import { addHealthEntry } from '../db/repo'
import { nowTime, today } from '../health/now'
import { entryTitle } from '../health/presets'
import { type Ongoing, ongoingSymptoms } from '../health/recovery'
import { useT } from '../i18n/context'
import type { HealthEntry, Person } from '../types'

/**
 * The symptoms still going on (health/recovery.ts), each with a Recovered button that records the
 * recovery as of now: one click on the day it is gone, no form. Another day, or a symptom no longer
 * listed, goes through Add entry → Recovery; a mistaken click is deleted from the log like any
 * entry. Shows nothing when nothing is ongoing.
 */
export function OngoingSymptoms({
  entries,
  persons,
  onSaved,
}: {
  entries: HealthEntry[]
  /** Named beside each symptom when there is more than one. */
  persons: Person[]
  onSaved: () => void | Promise<void>
}) {
  const { db } = useApp()
  const t = useT()
  const [busy, setBusy] = useState(false)
  const ongoing = useMemo(() => ongoingSymptoms(entries, today()), [entries])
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
        <span key={o.last.id} className="ongoing-item">
          <span>
            {persons.length > 1 && `${persons.find((p) => p.id === o.last.personId)?.displayName ?? ''}: `}
            {entryTitle(o.last, t)}
          </span>
          <span className="muted">{t('recovery.since', { date: o.since })}</span>
          <button type="button" className="small" disabled={busy} onClick={() => recover(o)}>
            {t('recovery.recovered')}
          </button>
        </span>
      ))}
    </div>
  )
}
