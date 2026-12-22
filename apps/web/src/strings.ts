// All UI text lives here so Bengali (Q12) can be added as a second dictionary later.
export const en = {
  appName: 'BusBook',
  business: 'Sarkar Auto',
  tagline: 'Fees, dues and receipts',
  nav: {
    home: 'Home',
    collect: 'Collect',
    dues: 'Dues',
    more: 'More',
  },
  home: {
    today: 'Today',
    collected: 'Collected',
    receipts: 'Receipts',
    expenses: 'Expenses',
    comingSoon: 'Phase 0 scaffold — screens arrive in Phase 1.',
  },
  status: {
    offline: 'You are offline',
    dbConnected: 'Database configured',
    dbMissing: 'Database not configured (set VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY)',
  },
  pwa: {
    updateReady: 'A new version is ready.',
    reload: 'Update',
    dismiss: 'Later',
  },
} as const

export type Strings = typeof en
export const t: Strings = en
