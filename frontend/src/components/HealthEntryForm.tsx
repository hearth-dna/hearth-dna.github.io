import { useEffect, useMemo, useState } from 'react'
import { useApp } from '../app/context'
import { addAttachment, requestPersistence } from '../attachments/store'
import { grantConsent, hasConsent } from '../consent/consent'
import { addHealthEntry, updateHealthEntry } from '../db/repo'
import type { HealthDraft } from '../documents/draft'
import { formatTags, parseTags, withValue } from '../health/log'
import { nowTime, today } from '../health/now'
import {
  type DetailValue,
  defaultBodyPart,
  detailFieldsOf,
  entryTitle,
  findPreset,
  type HealthPreset,
  presetNamed,
  presetOf,
  presetsFor,
  scaleStep,
} from '../health/presets'
import { healthCourses } from '../health/recovery'
import { useT } from '../i18n/context'
import { suggestConditions } from '../kb/conditions'
import {
  BODY_PARTS,
  BODY_SIDES,
  type BodySide,
  HEALTH_KIND_LABELS,
  type HealthEntry,
  type HealthKind,
  type Person,
} from '../types'
import { AttachmentPicker } from './AttachmentPicker'
import { ConditionPicker } from './ConditionPicker'
import { ConsentForm } from './ConsentForm'
import { DetailFields } from './DetailFields'
import { PresetSearch } from './PresetSearch'

/** Kinds usually recorded as they happen; the others mostly come from paper with no time on it. */
const TIMED: ReadonlySet<HealthKind> = new Set([
  'symptom',
  'recovery',
  'measurement',
  'medication',
  'procedure',
])
const KINDS = Object.keys(HEALTH_KIND_LABELS) as HealthKind[]

/** Which optional fields each type of entry shows; title, date, tags and text are always there. */
const FIELDS: Record<HealthKind, { value?: true; bodyPart?: true; severity?: true }> = {
  symptom: { bodyPart: true, severity: true },
  illness: {},
  recovery: {},
  measurement: { value: true, bodyPart: true },
  lab: {},
  imaging: { bodyPart: true },
  diagnosis: { bodyPart: true },
  medication: {},
  procedure: { bodyPart: true },
  letter: {},
  other: { bodyPart: true, severity: true },
}

const blank = (kind: HealthKind | null) => ({
  date: today(),
  time: kind && TIMED.has(kind) ? nowTime() : '',
  kind,
  title: '',
  body: '',
  source: '',
  bodyPart: '',
  side: '' as BodySide,
  severity: '',
  tags: '',
  value: '',
  value2: '',
  unit: '',
  preset: '',
  conditions: [] as string[],
  details: {} as Record<string, DetailValue>,
})

const text = (n: number | null) => (n === null ? '' : String(n))

/** A stored entry as the form holds it. */
const formOf = (e: HealthEntry): ReturnType<typeof blank> => ({
  date: e.date,
  time: e.time,
  kind: e.kind,
  title: e.title,
  body: e.body,
  source: e.source,
  bodyPart: e.bodyPart,
  side: e.side,
  severity: text(e.severity),
  tags: formatTags(e.tags),
  value: text(e.value),
  value2: text(e.value2),
  unit: e.unit,
  preset: presetOf(e)?.id ?? '',
  conditions: e.conditions,
  details: e.details,
})

/**
 * Add one health-log entry, or change a saved one (`edit`): the same fields, filled in, with the
 * person and the type fixed, and whatever the form does not show (a lab reading's reference range)
 * kept as it was.
 *
 * Adding: The user first picks what it is (symptom, measurement, lab result,
 * medication…); the form then shows only the fields that make sense for that type, with that
 * type's presets as one-click chips and as suggestions under the title while it is typed ("parac"
 * offers Paracetamol, "nuro" Ibuprofen; any other text is a custom entry) (for a recovery, the person's ongoing illnesses and symptoms). On the family page a person picker comes first. Saving for a
 * person the first time asks for the document consent (design §13.1).
 */
export function HealthEntryForm({
  persons,
  personId: initialPerson,
  draft,
  edit,
  entries = [],
  tagSuggestions,
  onSaved,
  onCancel,
}: {
  persons: Person[]
  personId: string
  /** Prefill from a document reader; skips the type picker. `files` are its pages, to keep. */
  draft?: { draft: HealthDraft; source: string; files?: File[] }
  /** The saved entry to change; files picked here are added to the ones it has. */
  edit?: { entry: HealthEntry; attached: number }
  /** The log, newest first: a preset starts where this person usually puts it (`defaultBodyPart`). */
  entries?: HealthEntry[]
  tagSuggestions: string[]
  onSaved: () => void
  onCancel: () => void
}) {
  const { db, kb } = useApp()
  const t = useT()
  const [personId, setPersonId] = useState(initialPerson)
  const [consented, setConsented] = useState<boolean | null>(null)
  const [form, setForm] = useState(() =>
    edit
      ? formOf(edit.entry)
      : draft
        ? { ...blank(null), ...draft.draft, source: draft.source }
        : blank(null),
  )
  const [staged, setStaged] = useState<File[]>(draft?.files ?? [])
  const [failed, setFailed] = useState<string[]>([])

  useEffect(() => {
    setConsented(null)
    if (personId) hasConsent(db, 'import_document', personId).then(setConsented)
  }, [db, personId])

  const kind = form.kind
  // The symptom's or procedure's detail fields: from the chosen preset, or a typed title that
  // matches one.
  const typed = kind ? detailFieldsOf({ kind, title: form.title }) : []
  const detailFields = findPreset(form.preset)?.details ?? (typed.length ? typed : undefined)
  const suggested = useMemo(
    () =>
      suggestConditions(kb, {
        title: form.title,
        body: form.body,
        tags: parseTags(form.tags),
        preset: form.preset,
      }),
    [kb, form.title, form.body, form.tags, form.preset],
  )
  // A saved reading keeps its number editable whatever its type: a lab value read wrong off paper.
  // A recovery names what it ends: the illnesses and symptoms still going on are one click.
  const ongoing = useMemo(
    () =>
      kind === 'recovery' && !edit
        ? healthCourses(
            entries.filter((e) => e.personId === personId),
            today(),
          ).ongoing.flatMap((o) => [o, ...o.symptoms])
        : [],
    [kind, edit, entries, personId],
  )
  const fields = kind ? { ...FIELDS[kind], ...(edit && edit.entry.value !== null && { value: true }) } : {}
  const preset = findPreset(form.preset)
  const pair = kind === 'measurement' ? preset?.pair : undefined
  // A rating offers its ten steps; a saved one that is not a whole step keeps the number box.
  const scale = kind === 'measurement' && /^(|[1-9]|10)$/.test(form.value.trim()) ? preset?.scale : undefined
  const numeric = (s: string) => s.trim() !== '' && Number.isFinite(Number(s))
  const presets = kind ? presetsFor(kind) : []
  const shown = (p: HealthPreset) => t(`preset.${p.id}`)
  // A preset's name in any language is saved as its title; a saved entry keeps the one it has.
  const named = form.title === edit?.entry.title ? undefined : presetNamed(presets, form.title, shown)
  const valid =
    !!personId &&
    !!kind &&
    form.title.trim() !== '' &&
    (!fields.value || (numeric(form.value) && (!pair || numeric(form.value2))))

  // The form as a preset starts it: named in the UI language, saved under the preset's own title.
  const started = (p: HealthPreset, title: string) => ({
    ...form,
    preset: p.id,
    kind: p.kind,
    title,
    bodyPart: defaultBodyPart(
      p,
      entries.filter((e) => e.personId === personId),
    ),
    tags: p.tags?.join(', ') ?? form.tags,
    unit: p.unit ?? '',
    value: '',
    value2: '',
    details: {},
  })

  const applyPreset = (p: HealthPreset) =>
    setForm(form.preset === p.id ? { ...form, preset: '' } : started(p, shown(p)))

  // A title that comes to name a preset (picked from the list, or typed whole) starts the entry
  // from it, like its chip; a saved entry only gets the new title.
  const typeTitle = (title: string) => {
    const p = edit ? undefined : presetNamed(presets, title, shown)
    setForm(p && p.id !== form.preset ? started(p, title) : { ...form, title })
  }

  const save = async () => {
    if (!valid || !kind) return
    // Only what the form shows for this type; the rest is a new entry's default or the saved value.
    const shown = {
      date: form.date,
      time: form.time,
      title: named?.title ?? form.title.trim(),
      body: form.body,
      tags: parseTags(form.tags),
      conditions: form.conditions,
      ...(fields.bodyPart && { bodyPart: form.bodyPart.trim(), side: form.side }),
      ...(fields.severity && { severity: form.severity !== '' ? Number(form.severity) : null }),
      ...(fields.value && { value2: pair ? Number(form.value2) : null, unit: form.unit.trim() }),
      ...(detailFields && { details: form.details }),
    }
    const value = fields.value ? Number(form.value) : null
    let entry: HealthEntry
    if (edit) {
      entry = { ...withValue(edit.entry, value), ...shown }
      await updateHealthEntry(db, entry)
    } else {
      entry = await addHealthEntry(db, { personId, kind, source: form.source, value, ...shown })
    }
    if (staged.length > 0) {
      await requestPersistence(db)
      const bad: string[] = []
      for (const [i, file] of staged.entries()) {
        // A file that will not store must not cost the user the text they just typed.
        try {
          await addAttachment(db, entry.id, personId, file, (edit?.attached ?? 0) + i)
        } catch {
          bad.push(file.name)
        }
      }
      if (bad.length > 0) {
        setFailed(bad)
        setStaged([])
        return
      }
    }
    onSaved()
  }

  const personPicker = !edit && persons.length > 1 && (
    <label className="field">
      {t('healthPage.colPerson')}
      <select value={personId} onChange={(e) => setPersonId(e.target.value)}>
        <option value="">{t('healthForm.pickPerson')}</option>
        {persons.map((p) => (
          <option key={p.id} value={p.id}>
            {p.displayName}
          </option>
        ))}
      </select>
    </label>
  )

  if (personId && consented === false)
    return (
      <div className="card inset">
        {personPicker}
        <ConsentForm
          kind="import_document"
          onCancel={onCancel}
          onConfirm={async () => {
            await grantConsent(db, 'import_document', personId)
            setConsented(true)
          }}
        />
      </div>
    )

  if (!kind)
    return (
      <div className="card inset">
        <h3>{t('healthForm.whatToAdd')}</h3>
        {personPicker}
        <div className="kindpicker">
          {KINDS.map((k) => (
            <button
              key={k}
              type="button"
              onClick={() =>
                setForm({ ...form, kind: k, time: form.time || (TIMED.has(k) ? nowTime() : '') })
              }
            >
              <strong>{t(`kind.${k}`)}</strong>
              <span className="muted">{t(`healthForm.hint.${k}`)}</span>
            </button>
          ))}
        </div>
        <div className="row mt-3">
          <button type="button" onClick={onCancel}>
            {t('common.cancel')}
          </button>
        </div>
      </div>
    )

  return (
    <div className="card inset">
      <div className="row">
        <h3 className="m-0">
          {t(edit ? 'healthForm.editEntry' : 'healthForm.newEntry', { kind: t(`kind.${kind}`) })}
        </h3>
        {!draft && !edit && (
          <button
            type="button"
            className="small"
            onClick={() => setForm({ ...blank(null), date: form.date, time: form.time })}
          >
            {t('healthForm.changeType')}
          </button>
        )}
      </div>
      {!edit && presets.length > 0 && (
        <div className="row presets">
          {presets.map((p) => (
            <button
              key={p.id}
              type="button"
              className={`tag${form.preset === p.id ? ' active' : ''}`}
              onClick={() => applyPreset(p)}
            >
              {t(`preset.${p.id}`)}
            </button>
          ))}
        </div>
      )}
      {ongoing.length > 0 && (
        <div className="row presets">
          {ongoing.map(({ last }) => (
            <button
              key={last.id}
              type="button"
              className={`tag${form.title === last.title ? ' active' : ''}`}
              onClick={() => setForm({ ...form, title: last.title })}
            >
              {entryTitle(last, t)}
            </button>
          ))}
        </div>
      )}
      <div className="row mt-3">
        {personPicker}
        <label className="field">
          {t('healthLog.date')}
          <input type="date" value={form.date} onChange={(e) => setForm({ ...form, date: e.target.value })} />
        </label>
        <label className="field">
          {t('healthForm.time')}
          <span className="row inline">
            <input
              type="time"
              value={form.time}
              onChange={(e) => setForm({ ...form, time: e.target.value })}
            />
            <button
              type="button"
              className="small"
              title={t('healthForm.nowHint')}
              onClick={() => setForm({ ...form, date: today(), time: nowTime() })}
            >
              {t('healthForm.now')}
            </button>
          </span>
        </label>
        <div className="field grow">
          {t(`healthForm.title.${kind}`)}
          <PresetSearch
            presets={presets}
            name={shown}
            value={form.title}
            onChange={typeTitle}
            onEnter={save}
            label={t(`healthForm.title.${kind}`)}
            placeholder={t(`healthForm.titlePlaceholder.${kind}`)}
          />
        </div>
      </div>
      {fields.value && (
        <div className="row mt-3">
          {scale ? (
            <label className="field">
              {t('healthLog.value')}
              <select value={form.value} onChange={(e) => setForm({ ...form, value: e.target.value })}>
                <option value="">—</option>
                {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
                  <option key={n} value={n}>
                    {scaleStep(scale, n, t)}
                  </option>
                ))}
              </select>
            </label>
          ) : (
            <label className="field">
              {pair ? t('healthLog.valueOf', { label: t(`preset.pair.${pair[0]}`) }) : t('healthLog.value')}
              <input
                type="number"
                inputMode="decimal"
                step={preset?.step ?? 'any'}
                value={form.value}
                onChange={(e) => setForm({ ...form, value: e.target.value })}
              />
            </label>
          )}
          {pair && (
            <label className="field">
              {t('healthLog.valueOf', { label: t(`preset.pair.${pair[1]}`) })}
              <input
                type="number"
                inputMode="decimal"
                step={preset?.step ?? 'any'}
                value={form.value2}
                onChange={(e) => setForm({ ...form, value2: e.target.value })}
              />
            </label>
          )}
          <label className="field">
            {t('healthLog.unit')}
            <input
              value={form.unit}
              placeholder={t('healthLog.unitPlaceholder')}
              onChange={(e) => setForm({ ...form, unit: e.target.value })}
            />
          </label>
        </div>
      )}
      <div className="row mt-3">
        {fields.bodyPart && (
          <label className="field">
            {t('healthLog.bodyPart')}
            <input
              list="body-parts"
              value={form.bodyPart}
              placeholder={t('healthLog.bodyPartPlaceholder')}
              onChange={(e) => setForm({ ...form, bodyPart: e.target.value })}
            />
            <datalist id="body-parts">
              {BODY_PARTS.map((b) => (
                <option key={b} value={b} label={t(`bodyPart.${b}`)} />
              ))}
            </datalist>
          </label>
        )}
        {fields.bodyPart && (
          <label className="field">
            {t('healthLog.side')}
            <select
              value={form.side}
              disabled={form.bodyPart.trim() === ''}
              onChange={(e) => setForm({ ...form, side: e.target.value as BodySide })}
            >
              <option value="">{t('healthLog.sideNone')}</option>
              {BODY_SIDES.map((s) => (
                <option key={s} value={s}>
                  {t(`side.${s}`)}
                </option>
              ))}
            </select>
          </label>
        )}
        {fields.severity && (
          <label className="field">
            {t('healthLog.severity')}
            <select value={form.severity} onChange={(e) => setForm({ ...form, severity: e.target.value })}>
              <option value="">{t('healthLog.notRated')}</option>
              {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => (
                <option key={n} value={n}>
                  {t('healthLog.outOfTen', { n })}
                </option>
              ))}
            </select>
          </label>
        )}
        <label className="field grow">
          {t('healthLog.tags')}
          <input
            list="health-tags"
            value={form.tags}
            placeholder={t('healthLog.tagsPlaceholder')}
            onChange={(e) => setForm({ ...form, tags: e.target.value })}
          />
          <datalist id="health-tags">
            {tagSuggestions.map((tag) => (
              <option key={tag} value={tag} />
            ))}
          </datalist>
        </label>
      </div>
      {detailFields && (
        <div className="row mt-3">
          <DetailFields
            fields={detailFields}
            value={form.details}
            onChange={(details) => setForm({ ...form, details })}
          />
        </div>
      )}
      <div className="mt-3">
        <ConditionPicker
          value={form.conditions}
          suggestions={suggested}
          onChange={(conditions) => setForm({ ...form, conditions })}
        />
      </div>
      <label className="field mt-3">
        {t(`healthForm.details.${kind}`)}
        <textarea
          value={form.body}
          placeholder={t(`healthForm.bodyPlaceholder.${kind}`)}
          onChange={(e) => setForm({ ...form, body: e.target.value })}
        />
      </label>
      <AttachmentPicker
        files={staged}
        onChange={setStaged}
        disabled={!db.persistent}
        notice={db.persistent ? undefined : t('attachments.notPersistent')}
      />
      {failed.map((name) => (
        <p key={name} className="muted">
          {t('attachments.saveFailed', { name })}
        </p>
      ))}
      {form.source && !edit && <p className="muted">{t('healthLog.transcribedNotice')}</p>}
      <div className="row mt-3">
        <button type="button" className="primary" disabled={!valid || consented !== true} onClick={save}>
          {t(edit ? 'common.save' : 'healthLog.saveEntry')}
        </button>
        <button type="button" onClick={onCancel}>
          {t('common.cancel')}
        </button>
      </div>
    </div>
  )
}
