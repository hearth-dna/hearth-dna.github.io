import { describe, expect, it } from 'vitest'
import { ASSISTANTS, assistantLink, MAX_URL } from './assistants'

const by = (id: string) => ASSISTANTS.find((a) => a.id === id) ?? ASSISTANTS[0]

describe('assistant links', () => {
  it('puts the text, encoded, in the prefill parameter of each provider that has one', () => {
    const text = 'Person A: CYP2C19 *2/*2 & clopidogrel?\nПочему?'
    for (const a of ASSISTANTS.filter((x) => x.prefill)) {
      const link = assistantLink(a, text)
      const url = new URL(link.url)
      expect(link.paste, a.id).toBe(false)
      expect(url.protocol, a.id).toBe('https:')
      expect(url.searchParams.get('q'), a.id).toBe(text)
    }
    expect(assistantLink(by('google'), 'x').url).toBe('https://www.google.com/search?udm=50&q=x')
    expect(assistantLink(by('claude'), 'x').url).toBe('https://claude.ai/new?q=x')
    expect(assistantLink(by('perplexity'), 'x').url).toBe('https://www.perplexity.ai/search?q=x')
  })

  it('opens an assistant without a prefill parameter on its own page, to paste into', () => {
    expect(assistantLink(by('gemini'), 'x')).toEqual({ url: 'https://gemini.google.com/app', paste: true })
    for (const a of ASSISTANTS) expect(new URL(a.home).protocol, a.id).toBe('https:')
  })

  it('pastes a text too long for an address', () => {
    expect(assistantLink(by('chatgpt'), 'a'.repeat(MAX_URL))).toEqual({
      url: 'https://chatgpt.com/',
      paste: true,
    })
    expect(assistantLink(by('chatgpt'), 'a'.repeat(MAX_URL - 100)).paste).toBe(false)
  })
})
