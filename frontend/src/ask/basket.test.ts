import { afterEach, describe, expect, it } from 'vitest'
import { type Basket, basket, merge, offer, pending, take } from './basket'

const empty: Basket = { question: '', keys: [], offered: {} }

describe('ask basket', () => {
  afterEach(() => basket.reset())

  it('adds records once, in the order they came', () => {
    expect(merge(['h:a:1', 'f:a:rs1'], ['f:a:rs1', 'h:a:2'])).toEqual(['h:a:1', 'f:a:rs1', 'h:a:2'])
  })

  it('counts what is ticked on the page with what is already in the pack', () => {
    let b = offer({ ...empty, keys: ['h:a:1'] }, 'log', ['h:a:1', 'h:a:2'])
    b = offer(b, 'dna', ['f:a:rs1'])
    expect(pending(b)).toEqual(['h:a:1', 'h:a:2', 'f:a:rs1'])
    expect(b.keys).toEqual(['h:a:1'])
  })

  it('replaces a list’s ticks, forgets a list with none, and keeps the object when nothing changed', () => {
    const b = offer(empty, 'log', ['h:a:1'])
    expect(offer(b, 'log', ['h:a:1'])).toBe(b)
    expect(offer(b, 'log', ['h:a:2']).offered).toEqual({ log: ['h:a:2'] })
    expect(offer(b, 'log', []).offered).toEqual({})
    expect(offer(empty, 'log', [])).toBe(empty)
  })

  it('takes the ticked records into the pack when Ask opens', () => {
    const b = take(offer({ ...empty, keys: ['h:a:1'] }, 'log', ['h:a:2']))
    expect(b.keys).toEqual(['h:a:1', 'h:a:2'])
    expect(take(b)).toBe(b)
  })

  it('keeps the question and the pack between pages', () => {
    basket.setQuestion('Why am I tired?')
    basket.offer('log', ['h:a:1'])
    basket.take()
    basket.offer('log', [])
    expect(basket.get()).toEqual({ question: 'Why am I tired?', keys: ['h:a:1'], offered: {} })
    basket.setKeys((keys) => keys.filter((k) => k !== 'h:a:1'))
    expect(basket.get().keys).toEqual([])
  })
})
