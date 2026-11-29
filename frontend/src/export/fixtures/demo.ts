import { gzipSync, strToU8 } from 'fflate'
import kb from '../../../public/kb.json'
import { type Container, type GenomeEntry, genomePath, serialiseContainer, sha256 } from '../container'

/**
 * The invented family behind the store screenshots (`mobile/fixtures/demo.hearth`): four people,
 * a genotype for every marker in the knowledge base, and a year of health-log entries. Nobody
 * real. The children's genotypes are drawn from the parents', so the family checks pass; the
 * chromosome and position columns are placeholders, since nothing shown depends on them.
 */
const PEOPLE = [
  { id: 'demo-anna', name: 'Anna Lind', label: 'mother', sex: 'female', year: 1984 },
  { id: 'demo-marek', name: 'Marek Lind', label: 'father', sex: 'male', year: 1982 },
  { id: 'demo-sofia', name: 'Sofia Lind', label: 'daughter', sex: 'female', year: 2012 },
  { id: 'demo-leo', name: 'Leo Lind', label: 'son', sex: 'male', year: 2016 },
] as const
const [ANNA, MAREK, SOFIA, LEO] = PEOPLE

/** One genotype per marker and person: parents picked by position in the list, children inherit. */
function genotypes(): Record<string, string[]> {
  const rows: Record<string, string[]> = Object.fromEntries(PEOPLE.map((p) => [p.id, []]))
  kb.entries.forEach((entry, i) => {
    const known = Object.keys(entry.genotypes)
    const mother = known[i % 3 === 2 ? 1 : 0]
    const father = known[i % 4 === 1 ? 1 : i % 7 === 3 ? 2 : 0]
    const child = (m: number, f: number) => {
      const pair = mother[m] + father[f]
      return known.includes(pair) ? pair : pair[1] + pair[0]
    }
    const calls = [mother, father, child(1, i % 2), child(i % 2, 1)]
    PEOPLE.forEach((p, n) => {
      rows[p.id].push(`${entry.rsid}\t1\t${1000 + i}\t${calls[n]}`)
    })
  })
  return rows
}

type Row = [
  person: string,
  date: string,
  kind: string,
  title: string,
  extra?: Record<string, string | number>,
]
const LOG: Row[] = [
  [
    ANNA.id,
    '2026-11-18',
    'lab',
    'Ferritin',
    { value: 18, unit: 'µg/L', body: 'Low end of the range; repeat in three months.' },
  ],
  [ANNA.id, '2026-11-18', 'lab', 'Vitamin D (25-OH)', { value: 52, unit: 'nmol/L' }],
  [
    ANNA.id,
    '2026-10-02',
    'symptom',
    'Migraine with aura',
    { body_part: 'head', severity: 6, tags: 'migraine' },
  ],
  [ANNA.id, '2026-06-14', 'diagnosis', 'Iron deficiency', { conditions: 'iron deficiency' }],
  [ANNA.id, '2026-06-20', 'medication', 'Iron bisglycinate 25 mg', { body: 'Once a day with food.' }],
  [MAREK.id, '2026-11-05', 'measurement', 'Blood pressure', { value: 134, value2: 86, unit: 'mmHg' }],
  [MAREK.id, '2026-09-12', 'lab', 'LDL cholesterol', { value: 3.9, unit: 'mmol/L' }],
  [MAREK.id, '2026-09-12', 'lab', 'HbA1c', { value: 5.6, unit: '%' }],
  [
    MAREK.id,
    '2026-08-03',
    'symptom',
    'Knee pain after running',
    { body_part: 'knees', side: 'left', severity: 4 },
  ],
  [
    MAREK.id,
    '2026-03-21',
    'imaging',
    'Knee X-ray',
    { body_part: 'knees', side: 'left', body: 'No fracture; mild joint-space narrowing.' },
  ],
  [
    SOFIA.id,
    '2026-10-27',
    'symptom',
    'Seasonal allergy',
    { body_part: 'eyes', severity: 3, tags: 'allergy' },
  ],
  [SOFIA.id, '2026-09-01', 'measurement', 'Height', { value: 158, unit: 'cm' }],
  [SOFIA.id, '2026-05-09', 'procedure', 'Dental check-up', { body_part: 'mouth' }],
  [LEO.id, '2026-11-11', 'symptom', 'Ear ache', { body_part: 'ears', side: 'right', severity: 5 }],
  [LEO.id, '2026-09-01', 'measurement', 'Height', { value: 139, unit: 'cm' }],
  [LEO.id, '2026-02-17', 'diagnosis', 'Lactose intolerance', { conditions: 'lactose intolerance' }],
]

export async function demo(): Promise<Uint8Array> {
  const genomes: Record<string, Uint8Array> = {}
  const entries: GenomeEntry[] = []
  for (const [personId, rows] of Object.entries(genotypes())) {
    const gz = gzipSync(strToU8(['# rsid\tchromosome\tposition\tgenotype', ...rows, ''].join('\n')), {
      mtime: 0,
    })
    const hash = await sha256(gz)
    genomes[genomePath(hash)] = gz
    entries.push({
      path: genomePath(hash),
      sha256: hash,
      person_id: personId,
      source_file_id: null,
      provider: 'generic',
      build: '37',
      kind: 'reconstructed',
    })
  }
  const created = '2026-11-20T09:00:00.000Z'
  const container: Container = {
    header: {
      format: 'hearth-dump',
      version: 2,
      generation: 1,
      device: 'demo-device',
      exported_at: created,
      encrypted: false,
    },
    manifest: { app_version: 'demo', profile: 'default', genomes: entries },
    journal: {
      persons: PEOPLE.map((p) => ({
        id: p.id,
        label: p.label,
        display_name: p.name,
        sex: p.sex,
        birth_year: p.year,
        notes: '',
        created_at: created,
      })),
      relationships: [ANNA, MAREK].flatMap((parent) =>
        [SOFIA, LEO].map((child) => ({ parentId: parent.id, childId: child.id })),
      ),
      source_files: [],
      consents: [],
      health_log: LOG.map(([person_id, date, kind, title, extra], i) => ({
        id: `demo-h${i + 1}`,
        person_id,
        date,
        time: '',
        kind,
        title,
        body: '',
        source: '',
        body_part: '',
        side: '',
        severity: null,
        tags: '',
        conditions: '',
        details: '',
        value: null,
        value2: null,
        unit: '',
        created_at: `${date}T09:00:00.000Z`,
        ...extra,
      })),
      notes: [],
      chats: [],
      sharing_log: [],
    },
    genomes,
  }
  return serialiseContainer(container)
}
