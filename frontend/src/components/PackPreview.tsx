import { useState } from 'react'
import { useApp } from '../app/context'
import { ASSISTANTS, type Assistant, assistantLink } from '../ask/assistants'
import { logSharing, newId, now } from '../db/repo'
import { useT } from '../i18n/context'
import type { Person } from '../types'

type Destination = 'clipboard' | 'share' | Assistant['id']

/**
 * The context pack as it will leave the device: the exact text, then one press to copy it, hand
 * it to the system share sheet where the browser has one, or open an assistant with it already
 * typed in. Opening an assistant copies the pack as well, so it can be pasted where the
 * assistant takes no prefilled message, the pack is too long for an address, or the assistant's
 * own app opens and drops it. The press is the confirmation: what leaves is the text above, and
 * a line under the buttons says how much of it there is. Each one is recorded in the sharing log
 * and chat history.
 */
export function PackPreview({
  pack,
  stats,
  people,
  question,
  realNames,
}: {
  pack: string
  stats: { chars: number; tokens: number; genotypes: number; healthEntries: number }
  /** The people whose records are in the pack. */
  people: Person[]
  question: string
  realNames: boolean
}) {
  const { db } = useApp()
  const t = useT()
  const [done, setDone] = useState<{ to: Destination; pasted?: boolean } | null>(null)
  const [failed, setFailed] = useState(false)
  const canShare = typeof navigator.share === 'function'
  const empty = people.length === 0

  const send = async (destination: Destination, pasted?: boolean) => {
    setDone(null)
    setFailed(false)
    try {
      if (destination === 'share') await navigator.share({ text: pack })
      else await navigator.clipboard.writeText(pack)
    } catch {
      // The share sheet was dismissed; a refused clipboard matters only when it is the whole point.
      if (destination === 'share') return
      if (destination === 'clipboard' || pasted) return setFailed(true)
    }
    await logSharing(db, 'copy-out', destination, pack)
    await db.exec(
      'INSERT INTO chat(id,person_ids,question,context_pack,tier,created_at) VALUES (?,?,?,?,?,?)',
      [newId(), people.map((p) => p.id).join(','), question, pack, 'copy-out', now()],
    )
    setDone({ to: destination, pasted })
  }
  const named = (d: Destination) => ASSISTANTS.find((a) => a.id === d)?.name ?? d

  return (
    <div className="card">
      <h2>
        {t('askPage.previewHeading', {
          chars: stats.chars.toLocaleString(),
          tokens: stats.tokens.toLocaleString(),
        })}
      </h2>
      <pre className="pack">{pack}</pre>
      <div className="row">
        <button type="button" className="primary" disabled={empty} onClick={() => send('clipboard')}>
          {t('askPage.copyButton')}
        </button>
        {canShare && (
          <button type="button" disabled={empty} onClick={() => send('share')}>
            {t('askPage.shareButton')}
          </button>
        )}
        {done && (
          <span className="ok" role="status">
            {done.to === 'share'
              ? t('askPage.shared')
              : done.to === 'clipboard'
                ? t('askPage.copied', { destination: done.to })
                : t(done.pasted ? 'askPage.pasted' : 'askPage.openedCopied', { assistant: named(done.to) })}
          </span>
        )}
        {failed && (
          <span className="danger" role="alert">
            {t('askPage.copyFailed')}
          </span>
        )}
      </div>
      <div className="row mt-3">
        <span>{t('askPage.openIn')}</span>
        {ASSISTANTS.map((a) => {
          const link = assistantLink(a, pack)
          // A link, so the browser opens it as the user's own click; nothing to open with no pack.
          return empty ? (
            <button key={a.id} type="button" className="small" disabled>
              {a.name}
            </button>
          ) : (
            <a
              key={a.id}
              className="btn small"
              href={link.url}
              target="_blank"
              rel="noreferrer"
              onClick={() => send(a.id, link.paste)}
            >
              {a.name}
            </a>
          )
        })}
      </div>
      {!empty && (
        <p className="muted">
          {t('askPage.confirmCounts', {
            genotypes: stats.genotypes,
            healthEntries: stats.healthEntries,
            people: people.length,
            peopleWord: people.length === 1 ? t('askPage.person') : t('askPage.peopleWord'),
            naming: realNames ? t('askPage.withRealNames') : t('askPage.pseudonymised'),
          })}
          . {t('askPage.confirmLogged')}.
        </p>
      )}
      {!empty && ASSISTANTS.some((a) => a.prefill && assistantLink(a, pack).paste) && (
        <p className="muted">{t('askPage.tooLong', { chars: stats.chars.toLocaleString() })}</p>
      )}
      <p className="muted">{t('askPage.trainingNotice')}</p>
    </div>
  )
}
