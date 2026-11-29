import { describe, expect, it } from 'vitest'
import { formatRoute, HOME, type Page, parseRoute } from './routes'

describe('routes', () => {
  const pages: Page[] = [
    HOME,
    { name: 'person', id: 'p-1' },
    { name: 'family' },
    { name: 'health', person: '' },
    { name: 'health', person: 'p 2' },
    { name: 'charts', person: '', metrics: [] },
    { name: 'charts', person: 'p 6', metrics: ['m:blood-pressure:0', 'm:blood-pressure:1'] },
    { name: 'charts', person: '', metrics: ['t:ferritin|ng/mL'] },
    { name: 'dna', person: '' },
    { name: 'dna', person: 'p 5' },
    { name: 'import', source: '', person: '' },
    { name: 'import', source: 'csv', person: '' },
    { name: 'import', source: 'document', person: 'p 3' },
    { name: 'import', source: '', person: 'p-4' },
    { name: 'ask' },
    { name: 'settings' },
  ]
  it('round-trips every page', () => {
    for (const p of pages) expect(parseRoute(formatRoute(p))).toEqual(p)
  })
  it('uses readable paths', () => {
    expect(formatRoute({ name: 'health', person: '' })).toBe('/health-log')
    expect(formatRoute({ name: 'health', person: 'abc' })).toBe('/health-log/abc')
    expect(formatRoute({ name: 'person', id: 'abc' })).toBe('/people/abc')
    expect(formatRoute({ name: 'dna', person: 'abc' })).toBe('/dna/abc')
    expect(formatRoute({ name: 'import', source: 'csv', person: 'abc' })).toBe('/import/csv/abc')
    expect(formatRoute({ name: 'charts', person: 'abc', metrics: ['m:weight'] })).toBe(
      '/charts/abc/m%3Aweight',
    )
    expect(parseRoute('/charts/abc')).toBeNull()
    expect(parseRoute('/import/nonsense')).toBeNull()
  })
  it('accepts the root, trailing slashes and a query string', () => {
    expect(parseRoute('/')).toEqual(HOME)
    expect(parseRoute('')).toEqual(HOME)
    expect(parseRoute('/health-log/')).toEqual({ name: 'health', person: '' })
    expect(parseRoute('/ask?profile=test')).toEqual({ name: 'ask' })
  })
  it('rejects unknown paths', () => {
    expect(parseRoute('/nope')).toBeNull()
    expect(parseRoute('/ask/extra')).toBeNull()
    expect(parseRoute('/people/a/b')).toBeNull()
  })
})
