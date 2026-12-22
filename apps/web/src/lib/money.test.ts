import { describe, expect, it } from 'vitest'
import { formatPaise, rupeesToPaise } from './money'

describe('formatPaise', () => {
  it('uses Indian digit grouping', () => {
    expect(formatPaise(14_000_000)).toBe('₹1,40,000')
    expect(formatPaise(1_00_00_000_00)).toBe('₹1,00,00,000')
  })
  it('hides paise when zero and shows two digits otherwise', () => {
    expect(formatPaise(140_000)).toBe('₹1,400')
    expect(formatPaise(140_050)).toBe('₹1,400.50')
    expect(formatPaise(140_005)).toBe('₹1,400.05')
  })
  it('handles zero, negatives and bigint', () => {
    expect(formatPaise(0)).toBe('₹0')
    expect(formatPaise(-5_000)).toBe('-₹50')
    expect(formatPaise(14_000_000n)).toBe('₹1,40,000')
  })
})

describe('rupeesToPaise', () => {
  it('parses plain, grouped and decimal input', () => {
    expect(rupeesToPaise('1400')).toBe(140_000)
    expect(rupeesToPaise('₹1,40,000')).toBe(14_000_000)
    expect(rupeesToPaise('1,400.5')).toBe(140_050)
    expect(rupeesToPaise(' 1400.05 ')).toBe(140_005)
  })
  it('rejects invalid input', () => {
    for (const bad of ['', 'abc', '1.234', '-100', '1e3', '.5']) {
      expect(rupeesToPaise(bad)).toBeNull()
    }
  })
})
