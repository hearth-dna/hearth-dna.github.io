/**
 * Pages as URLs, so a page can be bookmarked, reloaded and reached with Back/Forward.
 * Pure: `parseRoute`/`formatRoute` know nothing about `window`; `useRoute` wires them to history.
 * Person ids in paths are random ids, never names; URLs stay in this browser.
 */
import { useCallback, useEffect, useState } from 'react'

/** What the Import page opens straight away; '' for none. */
export const IMPORT_SOURCES = ['', 'dna', 'dna-batch', 'document', 'csv'] as const
export type ImportSource = (typeof IMPORT_SOURCES)[number]

export type Page =
  | { name: 'people' }
  | { name: 'person'; id: string }
  | { name: 'family' }
  /** `person` is '' for the whole family. */
  | { name: 'health'; person: string }
  /**
   * `/charts` is the last selection; `/charts/<person>/<metric>…` opens on those metrics (chart
   * keys, `charts/series.ts`) for that person, as a health-log entry's "Chart over time" does.
   */
  | { name: 'charts'; person: string; metrics: string[] }
  /** `person` is '' for everyone with DNA. */
  | { name: 'dna'; person: string }
  /** `/import`, `/import/<source>`, `/import/<source>/<person>`; `person` '' for none chosen. */
  | { name: 'import'; source: ImportSource; person: string }
  | { name: 'ask' }
  | { name: 'settings' }

export const HOME: Page = { name: 'people' }

/** '/health-log/abc' → { name: 'health', person: 'abc' }; anything unknown → null. */
export function parseRoute(path: string): Page | null {
  const parts = path
    .split(/[?#]/)[0]
    .split('/')
    .filter(Boolean)
    .map((s) => decodeURIComponent(s))
  const [head = '', id, ...rest] = parts
  if (head === 'import') {
    const source = (id === '-' ? '' : (id ?? '')) as ImportSource
    if (!IMPORT_SOURCES.includes(source) || rest.length > 1) return null
    return { name: 'import', source, person: rest[0] ?? '' }
  }
  if (head === 'charts') {
    if (id !== undefined && !rest.length) return null
    return { name: 'charts', person: id === '-' ? '' : (id ?? ''), metrics: rest }
  }
  if (rest.length) return null
  switch (head) {
    case '':
      return id === undefined ? HOME : null
    case 'people':
      return id === undefined ? HOME : { name: 'person', id }
    case 'health-log':
      return { name: 'health', person: id ?? '' }
    case 'dna':
      return { name: 'dna', person: id ?? '' }
    case 'family':
    case 'ask':
    case 'settings':
      return id === undefined ? { name: head } : null
    default:
      return null
  }
}

export function formatRoute(p: Page): string {
  switch (p.name) {
    case 'person':
      return `/people/${encodeURIComponent(p.id)}`
    case 'health':
      return p.person ? `/health-log/${encodeURIComponent(p.person)}` : '/health-log'
    case 'dna':
      return p.person ? `/dna/${encodeURIComponent(p.person)}` : '/dna'
    case 'import':
      // A person needs a source in front of it; '-' holds the place when none is chosen.
      return p.person
        ? `/import/${p.source || '-'}/${encodeURIComponent(p.person)}`
        : p.source
          ? `/import/${p.source}`
          : '/import'
    case 'charts':
      return p.metrics.length
        ? `/charts/${[p.person || '-', ...p.metrics].map(encodeURIComponent).join('/')}`
        : '/charts'
    default:
      return `/${p.name}`
  }
}

/**
 * The archive is a single HTML file opened from disk, where changing the path is not allowed,
 * so it keeps the route in the hash (`#/health-log`). The hosted app uses real paths and keeps
 * the query string (e.g. `?profile=`) untouched.
 */
const inHash = () => __HEARTH_ARCHIVE__ || location.protocol === 'file:'
/** Where the app is served from, without the trailing slash: '/app', or '' at a site root. */
const base = () => import.meta.env.BASE_URL.replace(/\/$/, '')
const current = () => {
  if (inHash()) return location.hash.replace(/^#/, '')
  const path = location.pathname
  // An address from before the app moved under /app/ (ADR 0011) still means the same page.
  return path === base() || path.startsWith(`${base()}/`) ? path.slice(base().length) || '/' : path
}
const href = (p: Page) =>
  inHash()
    ? `${location.pathname}${location.search}#${formatRoute(p)}`
    : `${base()}${formatRoute(p)}${location.search}`

export function useRoute(): [Page, (p: Page) => void] {
  const [page, setPage] = useState<Page>(() => parseRoute(current()) ?? HOME)

  // biome-ignore lint/correctness/useExhaustiveDependencies: normalise once on mount
  useEffect(() => {
    // Normalise unknown or aliased URLs ('/', '/people/') without adding a history entry.
    if (current() !== formatRoute(page) || !location.pathname.startsWith(base()))
      history.replaceState(null, '', href(page))
    const onPop = () => setPage(parseRoute(current()) ?? HOME)
    window.addEventListener('popstate', onPop)
    return () => window.removeEventListener('popstate', onPop)
  }, [])

  const navigate = useCallback((p: Page) => {
    if (current() !== formatRoute(p)) history.pushState(null, '', href(p))
    setPage(p)
    window.scrollTo(0, 0)
  }, [])

  return [page, navigate]
}
