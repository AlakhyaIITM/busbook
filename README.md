# 🚌 BusBook

**A phone-first fee, fleet and finance system for a school bus business — built to replace a 7-sheet Excel workbook, run at ₹0/month, and grow into an applied data science project.**

BusBook runs the day-to-day operations of **Sarkar Auto**, which provides school bus transport for Techno India Group Public School, Falakata (Alipurduar, West Bengal): about 180 students, 5 buses, 4 routes and 10 staff.

| | |
|---|---|
| **Owner** | Mrityunjay Sarkar, Sarkar Auto |
| **Built by** | Alakhya Sarkar, Data Analyst and Operations Manager (BS in Data Science, IIT Madras) |
| **Status** | 🏗️ Phase 0 (setup) in progress: PWA scaffold and database schema done |
| **Spec** | [`docs/SPEC.md`](docs/SPEC.md) |

---

## Why

Every fee payment is currently entered **three times**: a "P" in the student sheet, a row in the daily register, then an invoice made with a VBA macro and sent by hand on WhatsApp. Salaries, diesel and incentives are double-entered as well, names drift ("Nital" / "Nitai"), and it all lives on one Windows PC with no backup.

**BusBook's rule: every rupee in or out is entered once. Everything else is derived.**

```
Collect fee (one entry, ~10 sec)
        │
        ├─► months marked paid        (replaces the P/O grid)
        ├─► daily collection register (replaces "Daily")
        ├─► receipt number + PDF      (replaces the VBA invoice)
        ├─► one-tap share to WhatsApp
        ├─► staff 10% / school 5% incentive accrued
        └─► dashboard and P&L updated (replaces "Overview")
```

## Features

- **Amount-first fee collection.** Type the amount, and BusBook splits it across months (oldest first), handling partial payments and advance credit.
- **WhatsApp screenshot share-in.** Share a parent's UPI screenshot into the app; the amount and UTR are read automatically; duplicate UTRs are blocked.
- **Receipts as PDF**, shared to WhatsApp in one tap, with revisions and voids tracked in an audit log.
- **Monthly due list per bus** (English + বাংলা names), which also starts the staff incentive clock.
- **Incentive engine.** Staff get 10% on current-month fees after the due list is issued; the school gets 5% of collections from May to March.
- **Parent self-pay.** UPI deep link or QR code straight to Sarkar Auto's account, then "I've paid" and one-tap admin approval. No gateway fees.
- **Fleet and staff.** Document expiry alerts, fuel and mileage, salaries and advances.
- **Five roles:** Admin, Family (view all), School (limited view), Parents (shared login, no phone numbers shown) and Staff (own bus only).

## Tech stack (₹0/month)

| Layer | Choice |
|---|---|
| Frontend | React + TypeScript + Vite, Tailwind CSS, installable PWA |
| Backend | Supabase (Postgres, Auth, Storage, Row-Level Security) |
| Hosting | Cloudflare Pages |
| PDFs | Generated on the device (pdfmake / @react-pdf/renderer) |
| Sharing | Web Share API + Web Share Target API |
| Jobs and backups | GitHub Actions (cron) |
| Data science | Python, pandas, scikit-learn, LightGBM, statsmodels, OR-Tools |

## Roadmap

| Phase | Scope | Effort |
|---|---|---|
| **0 · Setup** | Repo, Supabase, Cloudflare Pages, auth, schema, nightly backup | 1 week |
| **1 · MVP** | Replaces Excel: students, fee collection, receipts, screenshot share-in, due lists, expenses, fuel, salaries, P&L, Excel import (59 functions) | 3–4 weeks |
| 🚦 **Gate** | One month run side by side with Excel; totals must match | — |
| **2 · Operations** | Incentives, parent portal + UPI, fare changes, alerts, vehicle and staff records, reports, roles (66 functions) | 4–6 weeks |
| **3 · Extras** | Staff app, offline mode, Bengali UI, GPS (12 functions) | 3+ weeks |
| **4 · AI & Data Science** | See below | 3–4 months |

## Phase 4: AI and data science

| # | Project | Techniques |
|---|---|---|
| 4.1 | Data foundation + EDA | SQL analytics views, ETL to Parquet, synthetic data generator, Pandera checks |
| 4.2 | **Payment screenshot extraction** | OCR (Tesseract/PaddleOCR) vs vision LLM with structured JSON output; fuzzy payer matching; evaluation per field |
| 4.3 | **Late-payment prediction** | Feature engineering, logistic regression → LightGBM, time-series CV, calibration, SHAP |
| 4.4 | Revenue forecast | Seasonal naive → ETS → Prophet; bottom-up forecast; prediction intervals |
| 4.5 | Fuel anomaly detection | km/l per bus, rolling median, MAD robust z-score |
| 4.6 | **Ask your data** | Text-to-SQL in English / বাংলা / Banglish, sqlglot guardrails, RLS-aware, eval set |
| 4.7 | Route optimisation | Distance matrix + OR-Tools capacitated VRP with time windows |

## Repository layout

```
busbook/
├─ apps/web/                # React PWA (Phase 0+)
├─ supabase/
│  ├─ migrations/           # SQL schema + RLS policies
│  └─ seed.sql              # synthetic seed data only
├─ scripts/
│  ├─ import-xlsm/           # Excel → Supabase migration + name clean-up
│  ├─ synthetic_data/       # fake data for the demo and tests
│  └─ github/               # creates labels, milestones and issues from the spec
├─ ml/                      # Phase 4 notebooks, models and eval reports
├─ .github/                 # workflows, issue templates
└─ docs/
   ├─ SPEC.md               # full requirements spec
   ├─ DECISIONS.md          # key decisions and why
   └─ issues.csv            # every function as a trackable issue
```

## Getting started

Needs Node 22.12+ and Docker. Everything below runs on your machine with synthetic data only.

**1. Backend** (Postgres, Auth, API and the Studio dashboard), from the repo root:

```bash
npx supabase start          # applies supabase/migrations/ and loads supabase/seed.sql
                            # Studio: http://127.0.0.1:54423 · API: http://127.0.0.1:54421
npx supabase stop           # when done (add --no-backup to wipe the data)
```

**2. Web app:**

```bash
cd apps/web
npm install
# point it at the local backend: create .env.local (not committed) with
#   VITE_SUPABASE_URL=http://127.0.0.1:54421
#   VITE_SUPABASE_PUBLISHABLE_KEY=<local publishable key, see supabase/README.md>
npm run dev -- --host       # http://localhost:5173 (and your Wi-Fi address for a phone)
```

For the real project use `.env` (copy `.env.example`) and apply the migrations as in
[`supabase/README.md`](supabase/README.md).

To load the project plan into GitHub Issues:

```bash
gh auth login
python3 scripts/github/create_issues.py AlakhyaIITM/busbook   # 5 milestones, labels, 153 issues (137 functions + 8 setup + 8 data science)
```

## Data and privacy

This repository is **public**: it holds code, the spec and plans only.

- **Real student and parent data never enters Git.** It lives only in Supabase, protected by row-level security. `.gitignore` blocks Excel files, CSV exports, database dumps and `.env`.
- **Secrets stay out of the code.** The Supabase service-role key and database URL live only in GitHub Actions secrets; only the public anon key is used in the frontend.
- **Backups never go to this repo.** The nightly database backup goes to a separate private repository or Google Drive.
- **The public demo runs on synthetic data**, generated by `scripts/synthetic_data/`.
- Personal data (phone numbers, names) is masked before any call to a cloud AI API.
- Business details in `docs/` (staff names, vehicles, figures, incentive terms) are shared with the consent of the people and parties involved.

## License

© 2026 Sarkar Auto. All rights reserved. See [LICENSE](LICENSE).
