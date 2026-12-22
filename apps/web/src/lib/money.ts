// Money is stored as integer paise (bigint in Postgres). Never use floats for rupees.

const inrWhole = new Intl.NumberFormat('en-IN', {
  style: 'currency',
  currency: 'INR',
  maximumFractionDigits: 0,
})
const inrPaise = new Intl.NumberFormat('en-IN', {
  style: 'currency',
  currency: 'INR',
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
})

/** 14000000 paise → "₹1,40,000" (paise shown only when non-zero). */
export function formatPaise(paise: number | bigint): string {
  const p = typeof paise === 'bigint' ? paise : BigInt(Math.trunc(paise))
  const negative = p < 0n
  const abs = negative ? -p : p
  const rupees = abs / 100n
  const rem = abs % 100n
  const text =
    rem === 0n ? inrWhole.format(Number(rupees)) : inrPaise.format(Number(rupees) + Number(rem) / 100)
  return negative ? `-${text}` : text
}

/** "1,400.50" or "1400" → 140050 paise. Returns null for invalid input. */
export function rupeesToPaise(input: string): number | null {
  const cleaned = input.replace(/[₹,\s]/g, '')
  if (!/^\d+(\.\d{1,2})?$/.test(cleaned)) return null
  const [whole, frac = ''] = cleaned.split('.')
  return Number(whole) * 100 + Number(frac.padEnd(2, '0'))
}
