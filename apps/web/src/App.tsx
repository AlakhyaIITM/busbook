import { formatPaise } from './lib/money'
import { isSupabaseConfigured } from './lib/supabase'
import { useOnline } from './lib/useOnline'
import { t } from './strings'
import { UpdatePrompt } from './UpdatePrompt'

const tiles = [
  { label: t.home.collected, value: formatPaise(0) },
  { label: t.home.receipts, value: '0' },
  { label: t.home.expenses, value: formatPaise(0) },
]

const navItems = [t.nav.home, t.nav.collect, t.nav.dues, t.nav.more]

export default function App() {
  const online = useOnline()

  return (
    <div className="mx-auto flex min-h-dvh max-w-md flex-col bg-stone-50 text-stone-900">
      <header className="bg-brand-700 px-4 pt-[max(env(safe-area-inset-top),1rem)] pb-4 text-white">
        <h1 className="text-xl font-semibold">{t.appName}</h1>
        <p className="text-sm text-brand-100">
          {t.business} · {t.tagline}
        </p>
      </header>

      {!online && (
        <div role="status" className="bg-stone-800 px-4 py-2 text-center text-sm text-white">
          {t.status.offline}
        </div>
      )}

      <main className="flex-1 space-y-4 p-4">
        <section>
          <h2 className="mb-2 text-sm font-medium text-stone-500">{t.home.today}</h2>
          <div className="grid grid-cols-3 gap-2">
            {tiles.map((tile) => (
              <div key={tile.label} className="rounded-xl bg-white p-3 shadow-sm">
                <div className="text-xs text-stone-500">{tile.label}</div>
                <div className="mt-1 text-lg font-semibold tabular-nums">{tile.value}</div>
              </div>
            ))}
          </div>
        </section>

        <p className="text-sm text-stone-500">{t.home.comingSoon}</p>
        <p role="status" className={`text-xs ${isSupabaseConfigured ? 'text-green-700' : 'text-red-700'}`}>
          {isSupabaseConfigured ? t.status.dbConnected : t.status.dbMissing}
        </p>
      </main>

      {/* Bottom nav: thumb-reachable on a phone held in one hand. */}
      <nav
        aria-label="Main"
        className="sticky bottom-0 grid grid-cols-4 border-t border-stone-200 bg-white pb-[env(safe-area-inset-bottom)]"
      >
        {navItems.map((item, i) => (
          <button
            key={item}
            type="button"
            aria-current={i === 0 ? 'page' : undefined}
            className={`min-h-12 text-sm ${i === 0 ? 'font-semibold text-brand-700' : 'text-stone-600'}`}
          >
            {item}
          </button>
        ))}
      </nav>

      <UpdatePrompt />
    </div>
  )
}
