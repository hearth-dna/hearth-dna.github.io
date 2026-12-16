import { existsSync, readdirSync, readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { LANGUAGES } from './languages'

// The landing page at the site root (landing/, ADR 0011) is plain HTML with its own strings.
const dir = `${__dirname}/../../../landing`
const html = readFileSync(`${dir}/index.html`, 'utf8')
const keys = [...html.matchAll(/data-i18n(?:-html|-aria|-title|-content)?="([^"]+)"/g)].map((m) => m[1])
const htmlKeys = [...html.matchAll(/data-i18n-html="([^"]+)"/g)].map((m) => m[1])
const options = [...html.matchAll(/<option value="([^"]+)"( data-dir="rtl")?>([^<]+)</g)]
const files = readdirSync(`${dir}/i18n`).filter((f) => f.endsWith('.json'))

describe('landing page languages', () => {
  it('offers exactly the languages the app ships, with their names and direction', () => {
    expect(options.map((o) => [o[1], o[3], o[2] ? 'rtl' : 'ltr'])).toEqual(
      LANGUAGES.map((l) => [l.code, l.name, l.dir]),
    )
    expect(files.map((f) => f.slice(0, -5)).sort()).toEqual(
      LANGUAGES.filter((l) => l.code !== 'en')
        .map((l) => l.code)
        .sort(),
    )
  })

  for (const f of files) {
    it(`${f} has every string of the page and nothing else`, () => {
      const dict = JSON.parse(readFileSync(`${dir}/i18n/${f}`, 'utf8')) as Record<string, string>
      expect(Object.keys(dict).sort()).toEqual([...new Set(keys)].sort())
      for (const [k, v] of Object.entries(dict)) {
        expect(v.trim(), k).not.toBe('')
        // Strings set as HTML may only emphasise; everything else is plain text.
        const tags = [...v.matchAll(/<\/?(\w+)/g)].map((m) => m[1])
        if (htmlKeys.includes(k))
          expect(
            tags.every((t) => t === 'strong'),
            k,
          ).toBe(true)
        else expect(tags, k).toEqual([])
      }
    })
  }
})

// Canonical links, the sitemap and link previews need absolute URLs; the address itself is filled
// in when the site is assembled (make pages-site), so none is committed.
describe('landing page addresses', () => {
  const pages = readdirSync(dir).filter((f) => f.endsWith('.html'))
  const sitemap = readFileSync(`${dir}/sitemap.xml`, 'utf8')
  const locs = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => m[1])

  it('lists every page in the sitemap, each with a canonical link to itself', () => {
    const urls = pages.map((f) => `{{SITE_URL}}/${f === 'index.html' ? '' : f}`)
    expect([...locs].sort()).toEqual([...urls].sort())
    pages.forEach((f, i) => {
      expect(readFileSync(`${dir}/${f}`, 'utf8'), f).toContain(`<link rel="canonical" href="${urls[i]}">`)
    })
  })

  // Search engines show the site's icon from the home page's links; Google wants a square of a
  // multiple of 48px it can fetch, and looks for /favicon.ico when it finds none.
  it('links an icon every page can fetch, with a 48px multiple for search results', () => {
    for (const f of pages) {
      const icons = [
        ...readFileSync(`${dir}/${f}`, 'utf8').matchAll(
          /<link rel="(?:icon|apple-touch-icon)" href="\/([^"]+)"/g,
        ),
      ]
      expect(icons.length, f).toBeGreaterThan(0)
      for (const [, file] of icons) expect(existsSync(`${dir}/${file}`), `${f}: ${file}`).toBe(true)
    }
    expect(html).toContain('<link rel="icon" href="/favicon.ico" sizes="48x48">')
  })

  it('writes its own address only as the placeholder', () => {
    const own = [
      ...[...html.matchAll(/property="og:(?:url|image)" content="([^"]+)"/g)].map((m) => m[1]),
      ...[...readFileSync(`${dir}/robots.txt`, 'utf8').matchAll(/^Sitemap: (.+)$/gm)].map((m) => m[1]),
    ]
    expect(own).toHaveLength(3)
    for (const url of own) expect(url.startsWith('{{SITE_URL}}/'), url).toBe(true)
  })
})
