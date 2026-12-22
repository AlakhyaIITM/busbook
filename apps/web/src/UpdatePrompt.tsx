import { useRegisterSW } from 'virtual:pwa-register/react'
import { t } from './strings'

export function UpdatePrompt() {
  const {
    needRefresh: [needRefresh, setNeedRefresh],
    updateServiceWorker,
  } = useRegisterSW()

  if (!needRefresh) return null

  return (
    <div role="alert" className="fixed inset-x-3 bottom-20 z-50 flex items-center gap-3 rounded-xl bg-stone-900 p-3 text-sm text-white shadow-lg">
      <span className="flex-1">{t.pwa.updateReady}</span>
      <button type="button" className="px-2 py-1 text-stone-300" onClick={() => setNeedRefresh(false)}>
        {t.pwa.dismiss}
      </button>
      <button
        type="button"
        className="rounded-lg bg-brand-600 px-3 py-1 font-medium"
        onClick={() => void updateServiceWorker(true)}
      >
        {t.pwa.reload}
      </button>
    </div>
  )
}
