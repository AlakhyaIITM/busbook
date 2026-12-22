# apps/web

BusBook PWA: React + TypeScript (strict) + Vite, Tailwind CSS v4, vite-plugin-pwa. Mobile-first.

## Run

```sh
cp ../../.env.example .env   # fill VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY only
npm install
npm run dev        # http://localhost:5173
npm run build      # type-check + production build into dist/ (with service worker)
npm run preview    # serve dist/ to test install/offline
npm run lint
npm test           # unit tests (vitest)
```

Node 22.12+ (see `.nvmrc`).

Only the Supabase **publishable (anon)** key goes in the frontend. Access is enforced by RLS.

## Layout

- `src/strings.ts` — all UI text (Bengali dictionary added later, Q12)
- `src/lib/money.ts` — paise ↔ ₹ with Indian grouping (₹1,40,000)
- `src/lib/supabase.ts` — Supabase client (null until env vars are set)
- `src/UpdatePrompt.tsx` — "new version ready" prompt from the service worker
- `public/` — favicon and PWA icons (generated from `favicon.svg`)

The service worker precaches the app shell only; Supabase data is never cached by it.
