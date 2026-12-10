# BusBook: Requirements Spec for Sarkar Auto School Bus Management

Dec 10, 2026 · Alakhya Sarkar (Data Analyst and Operations Manager) · Owner: Mrityunjay Sarkar

> The living version of this spec is the shared document "BusBook: Requirements Spec". This file is the copy kept in the repo.

## Overview

BusBook replaces the Excel workbook (StudentRecord, Daily, Invoice, Incentive, Employee, Fuel, Overview) with a phone-first web app that runs at ₹0 a month. Every rupee in or out is entered once; dues, daily register, receipts, incentives and P&L are derived from that single entry.

### Business snapshot (from the workbook 2026-27)

| Area | Current state |
| --- | --- |
| Owner | Mrityunjay Sarkar, Sarkar Auto, Subashpally, Jateswar, Alipurduar 735216 |
| Operations | Alakhya Sarkar, Data Analyst and Operations Manager |
| Client school | Techno India Group Public School, Falakata |
| Students | 180 on 4 routes: 5 (57), 11 (60), 7A (35), 7B (28) |
| Monthly fees | ₹700 to ₹2,300 per student; most pay ₹1,400 |
| Fee receipts | 1,071 entered by hand, Apr to Nov 2026 |
| Revenue | ₹19.94 lakh Apr to Nov; about ₹28 to 30 lakh a year |
| Vehicles | 5 buses + 1 stepney, with tax, insurance, PUCC, fitness dates |
| Staff | About 10 drivers, conductors and attendants; about ₹70,000 a month in salaries |
| Fuel | About ₹5.37 lakh so far this year |
| Invoices | One student, one month per invoice; VBA saves PDF; sent by hand on WhatsApp; now at #952 |

### Problems the app fixes

1. Each payment is entered three times: "P" in StudentRecord, a row in Daily, then an invoice.
2. Daily does not record which months a payment covers (₹2,800 = which two months?).
3. Salaries, diesel and incentives are also entered twice, so P&L can double count.
4. Free-text names drift: "Nital/Nitai Shil", "Shankar Dey/Deb", "WB 69 6065/6069".
5. Route and bus codes mix: "5" vs "5A/5B", "11" vs "11A".
6. Document expiry dates are half empty and nothing reminds you.
7. It works on one Windows PC only, with no backup and no phone access.

### Goals

- Record a payment and send its receipt on WhatsApp in under 15 seconds.
- Give the family, the school and parents their own view, each seeing only what they should.
- Cost ₹0 a month to run, with nightly backups.
- Serve as a GitHub portfolio project, ending with an AI and data science phase.

## Solution and tech stack

BusBook is a custom web app that installs on a phone like an app (a PWA), backed by Supabase and hosted free on Cloudflare Pages. Running cost is ₹0 a month, or about ₹800 a year with an optional custom domain.

| Layer | Choice | Why |
| --- | --- | --- |
| Frontend | React + TypeScript + Vite, Tailwind CSS, PWA | Installs on Android and opens on any PC |
| Database, login, files | Supabase (Postgres, auth, storage) | Real database with row-level security; 500 MB free per project, far more than needed |
| Hosting | Cloudflare Pages | Free, allows commercial use, deploys on every GitHub push |
| PDFs | Generated on the device (pdfmake or @react-pdf/renderer) | Receipts and due lists with no server |
| WhatsApp | Web Share API (phone) and WhatsApp Web link (PC) | One tap shares a PDF, free |
| Screenshot share-in | Web Share Target API | The app appears in Android's share menu |
| Backups | GitHub Actions nightly database export to a separate private repo or Google Drive (never this public repo) | Supabase free plan has no automatic backups |
| Scheduled jobs | GitHub Actions (cron) | Monthly dues, alerts, Phase 4 model scoring |

### Free-plan cautions

- Supabase pauses a free project after about a week with too little activity. Daily use and the nightly backup job keep it active.
- Supabase's free plan has no automatic backups, so the nightly export is required, plus a monthly Excel export.
- The data is standard Postgres, so moving to a paid plan or another host takes an afternoon.

The code repo is public (github.com/AlakhyaIITM/busbook). Real student and parent data lives only in Supabase and never enters Git; the public demo runs on synthetic data.

## Logins and permissions

Five roles exist; only Admin can change data, except parents submitting "I've paid".

| Role | Who | Sees | Can do | Hidden |
| --- | --- | --- | --- | --- |
| Admin | Alakhya Sarkar | Everything | Everything, at any time | Nothing |
| Sarkar Family | Mrityunjay Sarkar and family members | Everything, including revenue and profit | Search, view, download reports | No edits |
| School | Techno India Group Public School | Student records, dues, route lists, its own 5% incentive statement | Search, download student list and dues | Revenue, profit, expenses, fuel, salaries, staff incentives, parent phone numbers |
| Parents | One shared login for all parents | Student name, class, route, monthly fee, months due, total due, payment history | Search by name, enter amount, pay by UPI, submit "I've paid" with UTR or screenshot, download approved receipts | Phone numbers, guardian details, stops, all business figures |
| Staff (future) | One login per staff member | Due list for their own bus only: names, contact numbers, due months, totals; their own incentive | Call or WhatsApp parents | Other buses, revenue, expenses, salaries; no edits |

### Role rules

- Parent screen is search-only by default (no full list of 180 students); Admin can switch this.
- What the School login sees is a setting; expense amounts are hidden by default because they reveal revenue.
- Each staff member gets their own login so one can be switched off without changing anyone else's password.
- Every role is enforced in the database with row-level security, not only in the screens.

## Business rules

These rules decide how dues, payments, receipts and incentives are calculated; the app applies them automatically.

### Fee dues

- The academic year runs April to March.
- On the 1st of each month, every active student gets a due row for that month at their current fee.
- Month statuses: Due, Partly paid, Paid, O, Waived.
- "O" means the student is not boarding the bus that month: no fee is due and it never counts as a default.
- A student who joins mid-month gets a pro-rated first month.
- A student marked Left stops getting dues from that month; history is kept.
- Unpaid dues at year end carry into the next year.

### Amount-first payment allocation

- Admin (or a parent) enters an amount; the app splits it across months, oldest due month first.
- A shortfall leaves the last month Partly paid, with the balance carried forward.
- Money beyond all dues becomes advance credit for future months.
- Admin can override the split by hand (for example, "this is for December only").
- Example: fee ₹1,600, due since November, ₹4,000 paid → Nov paid, Dec paid, Jan ₹800 paid with ₹800 balance.

### Fare changes (Admin only)

- Change one student, one route, or everyone, by +₹X or +Y%, effective from a chosen month.
- Optional rounding to the nearest ₹50 or ₹100.
- Past months never change; only months from the effective month use the new fare.
- For advance already paid at the old fare, Admin chooses "honour old rate" or "charge the difference".
- A preview shows students affected and the change in monthly revenue before saving.
- Every change is kept in fee history and the audit log; an optional WhatsApp notice goes to parents.

### Receipts and edits

- Receipt numbers run in one series per year: SA/2026-27/0001 onwards.
- Each student gets their own receipt; siblings are not combined.
- Admin can edit, reallocate or void any payment at any time.
- An edited payment produces a revised receipt with the same number, marked "Revised".
- A voided receipt is kept, marked VOID, with its reason; nothing is ever hard-deleted.
- The same UTR cannot be recorded twice.

### Staff incentive (10%)

- Each bus has exactly one incentive receiver, with dates if it changes.
- A payment earns 10% for that bus's receiver only when both are true: the due list for that bus and month has been issued, and the payment is for the current month's fee.
- Payments for previous months and advance payments earn nothing.
- A payment covering several months earns incentive only on its current-month part.
- Example: on 15 Dec, ₹2,800 pays Nov and Dec at ₹1,400 each → incentive ₹140 (Dec only).
- Admin pays incentive in any amount; the payment posts as an expense and reduces the receiver's balance.

### School incentive (5%)

- Each month from May to March (April excluded), the school earns 5% of fees collected that month.
- The amount builds up as "Payable to school".
- Admin pays any amount at any time: monthly, at year end or in parts; each payment posts as an expense.
- Any unpaid balance carries into the next year.
- At current figures, May to November 2026 comes to about ₹92,120.

### Monthly due list (after the 10th)

- One A4 PDF page per bus, shared to that bus's staff on WhatsApp.
- Header: bus, route, incentive receiver, date issued.
- Columns: name in English and Bengali, contact, monthly fee, due months, total due.
- Generating the list records the issue date for that bus and month, which starts staff incentive eligibility.
- A list can be re-issued mid-month after payments come in.

## Payment flows

Every payment, however it arrives, ends in the same single record that updates dues, the daily register, the receipt, incentives and P&L.

| How the parent paid | What Admin does | Time |
| --- | --- | --- |
| Cash in hand | Collect Fee → search student → enter amount → Cash → Save → Share receipt | About 10 sec |
| UPI, screenshot sent on WhatsApp (most common) | Share the screenshot into BusBook → amount and UTR read automatically → pick student → Save → Share receipt | About 15 sec |
| UPI through the parent login | Approve the "I've paid" item in one tap; receipt goes out automatically | About 5 sec |

### Parent self-pay (no payment gateway)

1. Parent logs in with the shared parent login and searches the child's name.
2. Parent sees months due and enters an amount; the app shows months covered and any balance.
3. Tapping Pay opens a UPI link with Sarkar Auto's UPI ID, the amount and a note already filled in: the UPI app list on Android, GPay/PhonePe/Paytm buttons on iPhone, a QR code on a PC.
4. Money goes straight to Sarkar Auto's account at no cost.
5. Parent taps "I've paid" and enters the UTR or uploads the screenshot.
6. Admin checks the bank or UPI alert and taps Approve; the app records the payment and issues the receipt.

A free business UPI ID (PhonePe Business, Paytm for Business or BharatPe) is recommended over a personal one: pre-filled payment links work more reliably and every payment raises an instant alert.

### Payment gateway (later, optional)

- Gateways charge a platform fee on UPI (Razorpay: 2%, about ₹56,000 a year at current revenue), so none is used now.
- The payment step is built as a swappable module. If a free or cheap gateway is confirmed, it plugs in: payments then confirm themselves and receipts go out with no approval step.
- Check with the bank whether the 0.4% UPI MDR on some merchant payments above ₹2,000 (from 15 October 2026) applies to Sarkar Auto.

## User stories

Stories are grouped by role; each reads "As [role], I want [action] so that [benefit]" in short form.

### Admin: daily work

1. Enter an amount and let the app work out months paid, partial balance and advance credit.
2. Share a UPI screenshot from WhatsApp into the app and have the amount and UTR read for me.
3. Send the receipt to the parent on WhatsApp in one tap.
4. Edit, reallocate or void any payment at any time, with a revised receipt.
5. Be warned if the same UTR is entered twice.
6. Reprint or resend any old receipt.
7. See today's collection split into cash and UPI, to match cash in hand.
8. Approve parents' "I've paid" submissions in one tap.
9. Log an expense in three taps with a photo of the bill.
10. Log fuel with litres, rate and odometer reading.

### Admin: students and fees

11. Add a student mid-year with a pro-rated first month.
12. Store each student's name in English and Bengali.
13. Store two phone numbers per student.
14. Mark a student "O" (not boarding) for any month.
15. Mark a whole route "O" for a holiday month in one click.
16. Mark a student as left from a month, keeping history.
17. Change a student's route or stop from a date.
18. Set pickup only, drop only or both, each with its own fee.
19. Give a concession (fixed amount or %).
20. Change one student's fare from a chosen month.
21. Raise fares for a route or everyone by ₹ or %, with a preview.
22. Carry unpaid dues and advance credit into the new year.
23. Promote all classes at year end in one click.
24. Find a student even when the name is misspelled.

### Admin: dues and collection

25. See a defaulter list by route, month or minimum amount.
26. Generate one due-list PDF page per bus after the 10th and share it with that bus's staff.
27. Re-issue a due list mid-month after payments come in.
28. Send a WhatsApp reminder with the message pre-filled, and log when it was sent.

### Admin: incentives

29. Set one incentive receiver per bus.
30. Have 10% staff incentive calculated only on current-month fees after the due list is issued.
31. Pay staff incentive and see each receiver's balance.
32. Have the school's 5% (May to March) build up automatically.
33. Pay the school any amount at any time and give them a statement.

### Admin: vehicles and staff

34. Store each bus's documents with expiry dates and photos.
35. Get alerts 30, 15 and 3 days before any document expires.
36. Track servicing by km or date, plus tyres, repairs, breakdowns and fines.
37. Record which bus ran which route on a date (stepney swaps).
38. Track loan EMIs per bus.
39. Store staff details, licence expiry and police verification.
40. Pay salaries in full or in part and see who is still owed.
41. Record advances and recover them from salary.
42. Record bonuses (e.g. Puja bonus).
43. Share a salary slip PDF on WhatsApp.

### Admin: money and reports

44. See monthly P&L like the Overview sheet.
45. See profit, cost per km and cost per student for each bus and route.
46. Keep a cash book and a bank/UPI book.
47. Record money taken out and money put in by the owner.
48. Compare this year with last year month by month.
49. Export everything to Excel and PDF for the CA.

### Admin: system

50. Create and disable logins for Family, School, Parents and Staff.
51. Choose what the School and Parent logins can see.
52. See who changed what and when.
53. Have nightly automatic backups.
54. Import the current and older Excel files.
55. Switch between academic years.
56. Use the app in English or Bengali.
57. Keep working without internet and sync later.

### Sarkar Family

58. See every screen and report, including revenue and profit, without being able to change anything.
59. Download any receipt or report.

### School

60. See the student list, dues and route-wise lists.
61. See the school's own 5% incentive statement.
62. Download the student list and dues.

### Parents

63. Find my child by name and see months due and total due.
64. Enter an amount and see which months it covers.
65. Pay by UPI from the app list, app buttons or QR code.
66. Tell Sarkar Auto I've paid by entering the UTR or uploading the screenshot.
67. Download my child's receipts.
68. Ask for a stop change or "no bus next month".

### Staff (future)

69. See my bus's due list with call and WhatsApp buttons.
70. See my incentive earned and paid.
71. Mark pickup and drop.

## Function list

The app has 137 functions: 59 in Phase 1 (MVP, replaces Excel), 66 in Phase 2, 12 in Phase 3. Phase 4 (AI and data science) is listed in its own section.

### A. Dashboard

| ID | Function | Phase |
| --- | --- | --- |
| A1 | Today: collected (cash/UPI), receipts, expenses | 1 |
| A2 | This month: expected vs collected, dues, expenses, profit | 1 |
| A3 | Waiting items: parent approvals, expiries, unpaid salaries | 1 |
| A4 | Charts: revenue vs expense, profit trend, collection by route | 2 |
| A5 | Quick buttons: Collect Fee, Add Expense, Add Fuel, Due Lists | 2 |

### B. Students

| ID | Function | Phase |
| --- | --- | --- |
| B1 | Add, edit, search: name (English + Bengali), class, section, roll, guardian, two phones, route, stop, fee | 1 |
| B2 | Service type: pickup / drop / both | 1 |
| B3 | Start month with pro-rated first month | 1 |
| B4 | Status: Active / Left from a month | 1 |
| B5 | Mark "O" for any month | 1 |
| B6 | Student page: dues grid, payments, receipts, balance or credit | 1 |
| B7 | Spelling-tolerant name search | 1 |
| B8 | Fee history and fee change from a month | 2 |
| B9 | Concession or discount | 2 |
| B10 | Route or stop change from a date | 2 |
| B11 | Mark a whole route "O" for a holiday month | 2 |
| B12 | Bulk import or edit from Excel | 2 |
| B13 | Year-end class promotion and carry-forward | 2 |
| B14 | Student photo and emergency contact | 3 |

### C. Dues

| ID | Function | Phase |
| --- | --- | --- |
| C1 | Dues grid per route: Paid / Partly paid / O / Due, in colour | 1 |
| C2 | Totals per student: months and amounts paid and left | 1 |
| C3 | Defaulter list by route, month, minimum amount | 1 |
| C4 | Previous year's dues carried forward | 1 |
| C5 | WhatsApp reminder, message pre-filled | 2 |
| C6 | Reminder log | 2 |
| C7 | Optional late fee | 3 |

### D. Collect fee and receipt

| ID | Function | Phase |
| --- | --- | --- |
| D1 | Search by student name or phone | 1 |
| D2 | Amount-first split: oldest first, partial balance, advance credit | 1 |
| D3 | Manual override of the split | 1 |
| D4 | Method: Cash / UPI / Bank / Cheque, with reference or UTR | 1 |
| D5 | Screenshot share-in from WhatsApp, with amount and UTR read automatically | 1 |
| D6 | Duplicate UTR warning | 1 |
| D7 | Screenshot saved as proof | 1 |
| D8 | Automatic receipt number per year | 1 |
| D9 | Receipt PDF: letterhead, student, months, amount in words, balance, UPI QR | 1 |
| D10 | One-tap share to WhatsApp or WhatsApp Web | 1 |
| D11 | Reprint or resend any receipt | 1 |
| D12 | Edit any payment; revised receipt; audit log entry | 1 |
| D13 | Void with reason | 1 |
| D14 | Daily collection register | 1 |
| D15 | Approve or reject parent "I've paid" | 2 |
| D16 | Refunds | 2 |
| D17 | Monthly demand bill (optional) | 2 |

### E. Due list for bus staff

| ID | Function | Phase |
| --- | --- | --- |
| E1 | Generate one A4 PDF page per bus | 1 |
| E2 | Columns: name (English + Bengali), contact, fee, due months, total due | 1 |
| E3 | Header: bus, route, incentive receiver, date issued | 1 |
| E4 | Record issue date per bus per month | 1 |
| E5 | Share each page to that bus's staff on WhatsApp | 1 |
| E6 | Re-issue mid-month | 2 |

### F. Staff incentive (10%)

| ID | Function | Phase |
| --- | --- | --- |
| F1 | One incentive receiver per bus, with dates | 2 |
| F2 | Automatic 10% on current-month fees after due list issue | 2 |
| F3 | Split multi-month payments; incentive on current month only | 2 |
| F4 | Report per bus per month: earned / paid / balance | 2 |
| F5 | Pay incentive; posts expense | 2 |
| F6 | Manual adjustment with reason | 2 |

### G. School incentive (5%)

| ID | Function | Phase |
| --- | --- | --- |
| G1 | Automatic 5% of collected revenue, May to March | 2 |
| G2 | Payable-to-school running balance | 2 |
| G3 | Pay any amount any time; posts expense | 2 |
| G4 | School statement PDF | 2 |
| G5 | Balance carried into next year | 2 |

### H. Expenses

| ID | Function | Phase |
| --- | --- | --- |
| H1 | Add expense: date, category, bus or staff, amount, method, note | 1 |
| H2 | Bill photo | 1 |
| H3 | Edit or delete with audit log | 1 |
| H4 | Editable categories | 1 |
| H5 | Repeating expenses (EMI, insurance) with reminders | 2 |
| H6 | Vendor list | 2 |

### I. Fuel

| ID | Function | Phase |
| --- | --- | --- |
| I1 | Fuel entry: date, bus, route, litres, rate, amount | 1 |
| I2 | Counted in expenses automatically | 1 |
| I3 | Odometer, km per litre, cost per km | 2 |
| I4 | Sudden mileage-drop alert | 2 |
| I5 | Petrol pump credit account | 3 |

### J. Vehicles

| ID | Function | Phase |
| --- | --- | --- |
| J1 | Bus details: registration, chassis, engine, model, seats, route | 1 |
| J2 | Documents with expiry and photo: Tax, Insurance, PUCC, Fitness, Permit, RC | 1 |
| J3 | Expiry alerts at 30, 15, 3 days | 2 |
| J4 | Service schedule and history | 2 |
| J5 | Tyre, battery, repair, breakdown, fine logs | 2 |
| J6 | Bus-to-route assignment by date (stepney swaps) | 2 |
| J7 | Loan or EMI tracker | 2 |
| J8 | Breakdown-day log with optional parent notice | 2 |
| J9 | GPS tracking via driver's phone | 3 |

### K. Staff and salary

| ID | Function | Phase |
| --- | --- | --- |
| K1 | Staff details: name, role, phones, salary, bus or route | 1 |
| K2 | Pay salary, full or partial; posts expense | 1 |
| K3 | Outstanding salary per person | 1 |
| K4 | Advances and recovery | 2 |
| K5 | Bonuses | 2 |
| K6 | Licence expiry, ID proof, police verification, with alerts | 2 |
| K7 | Salary slip PDF to WhatsApp | 2 |
| K8 | Attendance, leave, deductions | 3 |

### L. Money

| ID | Function | Phase |
| --- | --- | --- |
| L1 | Cash book and bank/UPI book | 2 |
| L2 | Owner drawings and capital | 2 |
| L3 | Daily closing: counted vs expected cash | 2 |

### M. Reports

| ID | Function | Phase |
| --- | --- | --- |
| M1 | Monthly P&L | 1 |
| M2 | Collection by date range | 1 |
| M3 | Fuel by month and bus | 1 |
| M4 | Profit by route or bus | 2 |
| M5 | Cost per km, cost per student, mileage | 2 |
| M6 | Expenses by category | 2 |
| M7 | Year vs year | 2 |
| M8 | CA export (Excel and PDF) | 2 |
| M9 | Route-wise student list for the school | 2 |

### N. Fares

| ID | Function | Phase |
| --- | --- | --- |
| N1 | Change one student's fare from a month | 1 |
| N2 | Bulk change by route or all, +₹ or +%, with rounding | 2 |
| N3 | Preview of students and revenue affected | 2 |
| N4 | Advance paid: honour old rate or charge difference | 2 |
| N5 | New-year fare revision | 2 |
| N6 | WhatsApp fare-change notice | 2 |

### O. Parent portal

| ID | Function | Phase |
| --- | --- | --- |
| O1 | Shared parent login; search by name only | 2 |
| O2 | Dues, months, payment history; no phone numbers | 2 |
| O3 | Amount entry with month preview | 2 |
| O4 | UPI link (Android), app buttons (iPhone), QR (PC) | 2 |
| O5 | "I've paid" with UTR or screenshot | 2 |
| O6 | Download approved receipts | 2 |
| O7 | Stop change or "no bus next month" request | 3 |

### P. Staff app

| ID | Function | Phase |
| --- | --- | --- |
| P1 | Own-bus due list with call and WhatsApp buttons | 3 |
| P2 | Own incentive earned and paid | 3 |
| P3 | Pickup and drop check-in | 3 |

### Q. Users, settings and data

| ID | Function | Phase |
| --- | --- | --- |
| Q1 | Business profile: letterhead, logo, address, UPI ID | 1 |
| Q2 | School details on receipts | 1 |
| Q3 | Academic year: create, switch | 1 |
| Q4 | Receipt number format | 1 |
| Q5 | Create and disable logins; reset passwords | 1 |
| Q6 | Import current and older Excel files, with name clean-up | 1 |
| Q7 | Export everything to Excel | 1 |
| Q8 | Login visibility settings (School, Parent) | 2 |
| Q9 | Incentive rule settings | 2 |
| Q10 | Audit log viewer | 2 |
| Q11 | Recycle bin | 2 |
| Q12 | Bengali interface and receipt language option | 3 |
| Q13 | Offline entry with later sync | 3 |
| Q14 | Dark and large-text modes | 3 |

### R. Automatic jobs

| ID | Function | Phase |
| --- | --- | --- |
| R1 | Create monthly dues on the 1st | 1 |
| R2 | One payment updates dues, register, receipt number, P&L | 1 |
| R3 | Nightly backup to a separate private repo or Google Drive | 1 |
| R4 | Keep the free database active | 1 |
| R5 | Accrue staff and school incentives | 2 |
| R6 | Expiry, salary and approval alerts | 2 |
| R7 | Year-end carry-forward of dues, credits, incentive balances | 2 |

## Data model

Twenty-four Postgres tables hold the data; names come from dropdowns linked to these tables, so spellings cannot drift.

| Table | Holds | Key links |
| --- | --- | --- |
| academic_years | 2026-27 etc., start and end dates | All yearly data |
| routes | 5A, 5B, 7A, 7B, 11A, stops in order | Students, vehicles |
| stops | Stop name, order, times, GPS location | Routes |
| vehicles | Registration, chassis, engine, model, seats | Routes (by date) |
| vehicle_documents | Type, number, expiry, photo | Vehicles |
| vehicle_logs | Service, tyre, repair, breakdown, fine, odometer | Vehicles |
| staff | Name, role, phones, salary, licence expiry, verification | Vehicles, routes (by date) |
| incentive_receivers | One receiver per bus, from and to dates | Vehicles, staff |
| students | Names (English, Bengali), class, phones, guardian, route, stop, service type, status | Routes, stops |
| fee_history | Fee amount from a month | Students |
| fee_dues | One row per student per month: amount, status (Due, Partly paid, Paid, O, Waived) | Students |
| payments | Date and time, amount, method, UTR, screenshot, source (cash, screenshot, parent) | Students |
| payment_allocations | Which payment paid how much of which month | Payments, fee_dues |
| receipts | Number, version, status (active, revised, void), PDF | Payments |
| parent_submissions | "I've paid" claims awaiting approval | Students, payments |
| due_list_issues | Bus, month, issue date | Vehicles |
| staff_incentives | Earned per payment, paid, balance | Payments, incentive_receivers |
| school_incentives | Month, revenue, 5%, paid, balance | Academic years |
| expenses | Date, category, amount, method, note, bill photo | Vehicles, staff |
| fuel_logs | Date, litres, rate, amount, odometer | Vehicles |
| salary_payments | Staff, month, amount; advances and recoveries | Staff |
| reminders | Student, date sent, channel | Students |
| users | Login, role (admin, family, school, parent, staff) | Staff (for staff logins) |
| audit_log | Who, what, when, old value, new value | Every table |

The daily register, P&L, incentive reports and dues grid are views computed from these tables, not separate data entry.

## Phase 4: AI and data science

Phase 4 starts after Phases 1 to 3 are live and takes about 3 to 4 months part time; its data must be collected from Phase 1 onwards.

### Data to collect from day one

| Data | Used for |
| --- | --- |
| Exact payment date and time, plus month paid | Late-payment model (days late) |
| Odometer reading with every fuel entry | Mileage and fuel anomaly detection |
| Screenshots with the amount and UTR Admin confirmed | Labelled dataset for screenshot extraction |
| Reminder sent date and whether payment followed | Measuring if reminders work |
| GPS location of each stop | Route optimisation |
| Reason codes for "O" and for leaving | Churn analysis |
| Older Excel years imported | Longer history for forecasting |

### Sub-projects

| # | Sub-project | Goal | Techniques | Measure | Effort |
| --- | --- | --- | --- | --- | --- |
| 4.1 | Data foundation + EDA | Clean analysis data and a public synthetic demo | SQL views (window functions, CTEs), ETL to Parquet via GitHub Actions, synthetic data generator, EDA notebook, data quality checks (Pandera) | EDA report | 1 to 2 weeks |
| 4.2 | Screenshot extraction | Screenshot → amount, UTR, date, payer, app; then match to a student | Tesseract/PaddleOCR + OpenCV + regex baseline; vision LLM with JSON output (Gemini Flash, Pydantic); RapidFuzz name matching; phone-number masking | Per-field accuracy, top-1/top-3 match accuracy, time and cost per screenshot | 2 to 3 weeks |
| 4.3 | Late-payment prediction | Risk score per student per month; riskiest names top the due list | Feature engineering; logistic regression; LightGBM; TimeSeriesSplit; class weights; calibration; SHAP | AUC, precision for riskiest 20%, Brier score, effect on collections | 2 weeks |
| 4.4 | Revenue forecast | Expected collection for the rest of the year, with a range | Seasonal naive; ETS (statsmodels); Prophet or SARIMA; bottom-up model from 4.3 probabilities; prediction intervals | MAPE, MAE on rolling backtests | 1 to 2 weeks |
| 4.5 | Fuel anomaly detection | Alert on leaks, theft or engine faults | km per litre per bus; rolling median; MAD robust z-score | Alerts vs confirmed issues | 1 week |
| 4.6 | Ask your data | English, Bengali or mixed questions → SQL → table or chart | Text-to-SQL with schema prompting; sqlglot validation; read-only role and row-level security; multilingual eval set of about 100 questions | Correct-answer rate, unsafe queries blocked | 3 weeks |
| 4.7 | Route optimisation (optional) | Better stop order and route splits | Haversine or OSRM distance matrix; Google OR-Tools capacitated routing with time windows; km-to-diesel cost model | km and ₹ saved per year | 2 weeks |
| 4.8 | Portfolio packaging | Show the work | README with architecture and metrics, public synthetic demo, write-up, 2 to 3 minute video | — | 1 week |

### Supporting techniques across Phase 4

- Bengali transliteration of names (indic-transliteration vs LLM), checked against Admin's corrections.
- Before/after test of WhatsApp reminders using permutation tests or bootstrap.
- Experiment tracking with MLflow or JSON logs; monthly drift report.
- Nightly batch scoring through GitHub Actions, writing results back to Supabase.
- Optional RAG parent help bot (pgvector + free embeddings) over fee rules, timings and holidays.

### Free AI services and privacy

- Gemini API and Groq both have free tiers with rate limits; Groq returns an error instead of charging when limits are hit.
- Free Gemini usage may be used for training, so phone numbers and full names are masked before any cloud call, or a local model is used.

### Priority if time is short

1. 4.2 Screenshot extraction with eval report
2. 4.3 Late-payment model with SHAP
3. 4.4 Revenue forecast
4. 4.5 Fuel anomalies
5. 4.6 Ask your data

## Roadmap, migration and risks

Phases 0 to 3 take about 3 to 4 months part time; Phase 4 adds 3 to 4 months after that.

| Phase | Scope | Effort |
| --- | --- | --- |
| 0 · Setup | GitHub repo, Supabase, Cloudflare Pages, logins, database tables, nightly backup | 1 week |
| 1 · MVP | Replaces Excel; 59 functions | 3 to 4 weeks |
| Gate | One month run side by side with Excel; totals match | — |
| 2 · Operations | 66 functions | 4 to 6 weeks |
| 3 · Extras | 12 functions | 3 weeks or more |
| 4 · AI and data science | Sub-projects 4.1 to 4.8 | 3 to 4 months |

Excel stays in use until Phase 1 has run for one month alongside it with matching totals.

### Migration from Excel

1. A Python script reads the 2026-27 .xlsm (StudentRecord, Daily, Fuel, Employee) and older years.
2. It merges spelling variants (Nital/Nitai Shil, Shankar Dey/Deb, WB 69 6065/6069) into single records after Admin confirms each one.
3. Route codes are normalised (5 → 5A or 5B, 11 → 11A).
4. "P" months become paid dues; Daily rows become payments allocated to months, with mismatches listed for Admin to fix.
5. Bengali names are pre-filled by transliteration and corrected by Admin.
6. Receipt numbering continues from #953.
7. For one month, both systems run side by side; Excel is retired when collections, expenses and P&L match.

### Risks

| Risk | Mitigation |
| --- | --- |
| Data loss | Nightly backup to a separate private repo or Google Drive, plus monthly Excel export |
| Free plan pauses or changes | Daily use keeps it active; standard Postgres moves to a paid plan or another host in an afternoon |
| Parent login shared widely | Search-only parent screen; phone numbers never shown; only names and dues visible |
| Wrong payment recorded | Duplicate UTR check, screenshot kept as proof, edit and void with audit log |
| School infers revenue | Expense amounts hidden from School login by default |
| Real data leaking through the public repo | Real data only in Supabase; `.gitignore` blocks data files and `.env`; backups go elsewhere; demo uses synthetic data |
| Secrets exposed in public code | Service-role key and database URL only in GitHub Actions secrets; frontend uses the public anon key; RLS enforces access |
| Cloud AI sees personal data | Mask phone numbers and names before calls, or use a local model |

### Open items

- [ ] Choose a business UPI ID (PhonePe Business, Paytm for Business or BharatPe).
- [ ] Confirm with PhonePe Payment Gateway whether any per-transaction fee applies.
- [ ] Ask the bank whether the 0.4% UPI MDR on payments above ₹2,000 applies to Sarkar Auto.
- [ ] Confirm the School login should not see expense amounts.
- [ ] Decide receipt language: English only, or English and Bengali.
- [ ] Pick the month for the side-by-side run with Excel.
