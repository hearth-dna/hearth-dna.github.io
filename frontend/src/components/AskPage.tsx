import { useEffect, useMemo, useState } from 'react'
import { useApp } from '../app/context'
import { basket, useBasket } from '../ask/basket'
import { buildContextPack, packStats } from '../ask/contextPack'
import { classifyQuestion, TEMPLATE_FOR } from '../ask/intent'
import { type AskData, itemLabel, packPeople, resolve } from '../ask/items'
import { PROMPTS } from '../ask/prompts'
import { type ItemKey, parseKey, recommend } from '../ask/recommend'
import { listHealthLog, personCallsFor } from '../db/repo'
import { useT } from '../i18n/context'
import { computeFindings } from '../kb/kb'
import type { Call } from '../types'
import { AskSearch } from './AskSearch'
import { AskSuggestions } from './AskSuggestions'
import { PackPreview } from './PackPreview'

/**
 * Ask, tiers 0 and 2 (docs/design.md §6.3). The question is classified locally (medication, labs,
 * symptoms…), which picks a prompt template and suggests records; the user can also search the
 * health log and DNA for anything else. Only records the user includes go into the pack, which is
 * previewed exactly as copied, right under what is in it, with the search for more records
 * last. Nothing is sent by the app; every copy is the user's own press and is logged.
 * The question and the included records live in the Ask basket, so records ticked on other pages
 * arrive here and both survive a visit to another page. `onBack` returns to the page Ask was
 * opened from, when there is one.
 */
export function AskPage({ onBack }: { onBack?: () => void }) {
  const { db, kb, persons } = useApp()
  const t = useT()
  const { question, keys: included } = useBasket()
  const setQuestion = basket.setQuestion
  const setIncluded = basket.setKeys
  // The people the included records belong to, or the only person there is.
  const [selected, setSelected] = useState<string[]>(() => {
    const of = new Set(included.map((k) => parseKey(k)?.personId))
    return persons.filter((p) => of.has(p.id) || persons.length === 1).map((p) => p.id)
  })
  const [data, setData] = useState<AskData>({ findingsBy: {}, healthBy: {}, rawBy: {} })
  const [realNames, setRealNames] = useState(false)
  const [compact, setCompact] = useState(true)
  const [evidence, setEvidence] = useState(true)
  const [templateId, setTemplateId] = useState(PROMPTS[0].id)
  const [templateChosen, setTemplateChosen] = useState(false)

  // Load kb findings and the health log once per selected person.
  useEffect(() => {
    let live = true
    ;(async () => {
      for (const id of selected) {
        if (data.findingsBy[id] && data.healthBy[id]) continue
        const [calls, health] = await Promise.all([
          personCallsFor(
            db,
            id,
            kb.entries.map((e) => e.rsid),
          ),
          listHealthLog(db, id),
        ])
        if (!live) return
        const findings = computeFindings(kb, calls)
        // What was included and is gone since (a deleted entry, a raw lookup from an earlier visit).
        basket.setKeys((keys) =>
          keys.filter((k) => {
            const key = parseKey(k)
            if (key?.personId !== id) return true
            if (key.kind === 'h') return health.some((h) => h.id === key.id)
            return key.kind === 'f' && findings.some((f) => f.entry.rsid === key.id)
          }),
        )
        setData((d) => ({
          ...d,
          findingsBy: { ...d.findingsBy, [id]: findings },
          healthBy: { ...d.healthBy, [id]: health },
        }))
      }
    })()
    return () => {
      live = false
    }
  }, [selected, db, kb, data.findingsBy, data.healthBy])

  const people = persons.filter((p) => selected.includes(p.id))
  const intents = useMemo(
    () => classifyQuestion(question, kb, selected.length),
    [question, kb, selected.length],
  )
  const suggestions = useMemo(
    () =>
      recommend(
        kb,
        question,
        intents,
        selected
          .filter((id) => data.findingsBy[id])
          .map((id) => ({ personId: id, findings: data.findingsBy[id], health: data.healthBy[id] ?? [] })),
      ),
    [kb, question, intents, selected, data],
  )

  // Follow the question's type until the user picks a template themselves.
  useEffect(() => {
    if (!templateChosen && intents[0]) setTemplateId(TEMPLATE_FOR[intents[0].type])
  }, [intents, templateChosen])

  const lower = question.toLowerCase()
  const named = persons.filter(
    (p) => p.displayName.length >= 2 && new RegExp(`\\b${p.displayName.toLowerCase()}\\b`, 'u').test(lower),
  )
  const mentioned = named.filter((p) => !selected.includes(p.id))
  const includedSet = new Set(included)
  const toggle = (key: ItemKey) =>
    setIncluded((keys) => (keys.includes(key) ? keys.filter((k) => k !== key) : [...keys, key]))
  const setPerson = (id: string, on: boolean) => {
    setSelected((s) => (on ? [...s, id] : s.filter((x) => x !== id)))
    if (!on) setIncluded((keys) => keys.filter((k) => parseKey(k)?.personId !== id))
  }
  const addRaw = (personId: string, calls: Call[]) =>
    calls.length &&
    setData((d) => ({
      ...d,
      rawBy: {
        ...d.rawBy,
        [personId]: { ...d.rawBy[personId], ...Object.fromEntries(calls.map((c) => [c.rsid, c])) },
      },
    }))

  const packed = packPeople(included, data, persons, selected)
  const template = PROMPTS.find((p) => p.id === templateId)
  const options = { question, people: packed, realNames, template, compact, evidence }
  const pack = buildContextPack(options)
  const stats = packStats(options, pack)

  return (
    <div>
      {onBack && (
        <button type="button" onClick={onBack}>
          {t('common.back')}
        </button>
      )}
      <h1>{t('askPage.title')}</h1>
      <p className="muted">{t('askPage.intro')}</p>
      <div className="card">
        <label className="field">
          {t('askPage.question')}
          <textarea
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
            placeholder={t('askPage.questionPlaceholder')}
          />
        </label>
        <div className="row mt-3">
          <span>{t('askPage.people')}</span>
          {persons.map((p) => (
            <label className="check m-0" key={p.id}>
              <input
                type="checkbox"
                checked={selected.includes(p.id)}
                onChange={(e) => setPerson(p.id, e.target.checked)}
              />
              <span>{p.displayName}</span>
            </label>
          ))}
        </div>
      </div>

      <AskSuggestions
        intents={intents}
        templateId={templateId}
        onTemplate={(id) => {
          setTemplateId(id)
          setTemplateChosen(true)
        }}
        mentioned={mentioned}
        onSelectPerson={(id) => setPerson(id, true)}
        suggestions={suggestions}
        data={data}
        people={people}
        included={includedSet}
        onToggle={toggle}
      />

      <div className="card">
        <div className="card-head">
          <h2>
            {t('askPage.includedHeading')}{' '}
            <span className="muted">
              {t('askPage.includedStats', {
                genotypes: stats.genotypes,
                healthEntries: stats.healthEntries,
                people: packed.length,
              })}
            </span>
          </h2>
          {included.length > 0 && (
            <button type="button" className="small" onClick={() => setIncluded(() => [])}>
              {t('askPage.removeAll')}
            </button>
          )}
        </div>
        {packed.length === 0 ? (
          <p className="muted">
            {t('askPage.nothingIncluded')} {t('askPage.fromPages')}
          </p>
        ) : (
          packed.map((pp) => (
            <div key={pp.person.id}>
              <h3>{pp.person.displayName}</h3>
              <ul className="picklist">
                {included
                  .map((k) => resolve(k, data))
                  .filter((r) => r && r.personId === pp.person.id)
                  .map(
                    (r) =>
                      r && (
                        <li key={r.key}>
                          <button type="button" className="small" onClick={() => toggle(r.key)}>
                            {t('askPage.remove')}
                          </button>
                          <span>{itemLabel(r, t('askPage.undescribed'))}</span>
                        </li>
                      ),
                  )}
              </ul>
            </div>
          ))
        )}
        <div className="row mt-3">
          <label className="field">
            {t('askPage.promptTemplate')}
            <select
              value={templateId}
              onChange={(e) => {
                setTemplateId(e.target.value)
                setTemplateChosen(true)
              }}
            >
              {PROMPTS.map((p) => (
                <option key={p.id} value={p.id}>
                  {t(p.titleKey)}
                </option>
              ))}
            </select>
          </label>
          <label className="check m-0">
            <input type="checkbox" checked={compact} onChange={(e) => setCompact(e.target.checked)} />
            <span>{t('askPage.compact')}</span>
          </label>
          <label className="check m-0">
            <input type="checkbox" checked={evidence} onChange={(e) => setEvidence(e.target.checked)} />
            <span>{t('askPage.evidenceNotes')}</span>
          </label>
          <label className="check m-0">
            <input type="checkbox" checked={realNames} onChange={(e) => setRealNames(e.target.checked)} />
            <span>{t('askPage.realNames')}</span>
          </label>
        </div>
        {!realNames && named.length > 0 && (
          <p className="warn">
            {t('askPage.namesWarning', { names: named.map((p) => p.displayName).join(', ') })}
          </p>
        )}
      </div>

      <PackPreview
        pack={pack}
        stats={stats}
        people={packed.map((p) => p.person)}
        question={question}
        realNames={realNames}
      />

      {people.length > 0 && (
        <AskSearch people={people} data={data} included={includedSet} onToggle={toggle} onRaw={addRaw} />
      )}
    </div>
  )
}
