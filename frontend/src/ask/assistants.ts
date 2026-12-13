/**
 * Chat assistants a context pack can be opened in. Where the assistant takes a prefilled message
 * (`prefill`), the text rides in the address (`?q=`), so it reaches the provider and the browser
 * history. Where it does not, or the text is too long for an address, the pack is copied and the
 * assistant's own page (`home`) opened to paste it into. The pack preview confirms and logs each
 * one like a copy. Opened as an ordinary link, which the phone apps hand to the system browser.
 */

export interface Assistant {
  id: 'chatgpt' | 'claude' | 'gemini' | 'google' | 'mistral' | 'perplexity' | 'copilot' | 'grok' | 'deepseek'
  name: string
  home: string
  /** The address a message is appended to, where the assistant reads one from its address. */
  prefill?: string
}

export const ASSISTANTS: Assistant[] = [
  { id: 'chatgpt', name: 'ChatGPT', home: 'https://chatgpt.com/', prefill: 'https://chatgpt.com/?q=' },
  { id: 'claude', name: 'Claude', home: 'https://claude.ai/new', prefill: 'https://claude.ai/new?q=' },
  { id: 'gemini', name: 'Gemini', home: 'https://gemini.google.com/app' },
  // Google search in AI Mode (udm=50).
  {
    id: 'google',
    name: 'Google AI Mode',
    home: 'https://www.google.com/search?udm=50',
    prefill: 'https://www.google.com/search?udm=50&q=',
  },
  {
    id: 'mistral',
    name: 'Mistral',
    home: 'https://chat.mistral.ai/chat',
    prefill: 'https://chat.mistral.ai/chat?q=',
  },
  {
    id: 'perplexity',
    name: 'Perplexity',
    home: 'https://www.perplexity.ai/',
    prefill: 'https://www.perplexity.ai/search?q=',
  },
  {
    id: 'copilot',
    name: 'Copilot',
    home: 'https://copilot.microsoft.com/',
    prefill: 'https://copilot.microsoft.com/?q=',
  },
  { id: 'grok', name: 'Grok', home: 'https://grok.com/', prefill: 'https://grok.com/?q=' },
  { id: 'deepseek', name: 'DeepSeek', home: 'https://chat.deepseek.com/' },
]

/** Longer addresses are cut or refused by browsers and servers; such a pack is pasted instead. */
export const MAX_URL = 8000

/**
 * Where the assistant opens: with the text already typed in, or (`paste`) on its own page, for
 * the text to be copied first and pasted there.
 */
export function assistantLink(a: Assistant, text: string): { url: string; paste: boolean } {
  const url = a.prefill ? `${a.prefill}${encodeURIComponent(text)}` : ''
  return url && url.length <= MAX_URL ? { url, paste: false } : { url: a.home, paste: true }
}
