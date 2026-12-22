# Decisions

Short records of key choices and why they were made. Newest first.

| # | Date | Decision | Why | Alternatives rejected |
|---|---|---|---|---|
| D12 | 2026-12-23 | Roles read from `public.users`; base tables open only to admin/family (and staff for own bus); school reads students through a safe-column view, parents only through search/dues/history functions | RLS filters rows, not columns, and every login shares Postgres's `authenticated` role, so phones/guardian/stop can only be hidden by not exposing the base table. Functions also enforce search-only (3+ letters, max 10) for the shared parent login | Column GRANTs (can't differ per login); `security_invoker` views (would need base-table access, exposing phones); a separate contacts table (breaks the 24-table model) |
| D11 | 2026-12-10 | Code repo is public; business details in docs shared with consent; real student/parent data never in Git; backups to a separate private location | Portfolio visibility; the people and parties named agreed in writing | Private repo + separate public demo repo |
| D10 | 2026-12-10 | AI and data science is the final phase (Phase 4), but its data is collected from Phase 1 | Models need history; the core app must work first | Building AI features before the MVP |
| D9 | 2026-12-10 | Text-to-SQL over RAG for "ask your data" | Business data is tabular, not documents | RAG over exported reports |
| D8 | 2026-12-09 | One shared parent login: names and dues visible, phone numbers hidden, search-only by default | Simplest for parents; nothing private except phone numbers | Per-family logins; name + phone check |
| D7 | 2026-12-09 | Admin can always record and edit payments; WhatsApp screenshots are shared into the app | Most parents pay by UPI and send a screenshot on WhatsApp | Parent self-pay only |
| D6 | 2026-12-09 | No payment gateway now; direct UPI link/QR + "I've paid" + one-tap approval; the gateway step is swappable | Gateways charge about 2% on UPI (about ₹56k/yr) | Razorpay, Cashfree |
| D5 | 2026-12-09 | Staff incentive 10% to one receiver per bus, current-month fees only, after due list issue; school 5% of collections May to March | The owner's existing business rules | — |
| D4 | 2026-12-09 | Amount-first collection: the amount entered is split oldest month first | Matches how parents actually pay (partial, multi-month) | Ticking months by hand |
| D3 | 2026-12-09 | Separate receipt per student (siblings not combined) | Owner's preference; simpler | Family receipts |
| D2 | 2026-12-09 | Single-entry principle: one payment record derives dues, register, receipt, incentives, P&L | Excel needed 3 entries per payment and double-counted expenses | Keep separate registers |
| D1 | 2026-12-09 | React PWA + Supabase + Cloudflare Pages | ₹0/month, real Postgres + RLS, works on phone and PC, good portfolio stack | Google Sheets + Apps Script, Zoho, Vyapar, AppSheet, native Android, improved VBA |
