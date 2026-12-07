# Bit by Bit 🛍️

**Own it bit by bit.**

**Bit by Bit helps small South African shops run lay-bys digitally, so customers can pay off goods in instalments with no interest and no debt, and shop owners always know who has paid what.**

## **👉 [Try the live app](https://bit-by-bit-xpql.vercel.app)**

| | |
|---|---|
| 🌐 Live app | [bit-by-bit-xpql.vercel.app](https://bit-by-bit-xpql.vercel.app) |
| ⚙️ API health check (for developers) | [bit-by-bit-api.onrender.com/api/health](https://bit-by-bit-api.onrender.com/api/health) (free plan: the first request can take up to a minute while it wakes up) |
| 🎨 Stitch designs | [View designs](https://stitch.google.com/projects/10601282457004177971) |

**Demo videos (Loom)**
- [Part 1: Pitch and demo](https://www.loom.com/share/4d8cb2d0a224459c94116a401b6623f0)
- [Part 2: Demo continued](https://www.loom.com/share/57d46a717af24f6aac323089520fdf88)

### Test logins
| Role | Email | Password |
|---|---|---|
| Shop owner (Kasi Kids Wear) | owner@bit-by-bit.test | BitByBit2026! |
| Customer (Thandi Mokoena) | customer@bit-by-bit.test | BitByBit2026! |

They come with 3 demo lay-bys: one on track (with a slip waiting for review), one overdue and high risk, and one paid up and ready to collect.

---

## 📄 Docs
- [BUSINESS.md](./BUSINESS.md): problem, customer, impact, business model, go-to-market, competition
- [Product Requirements (PRD)](./docs/PRD.md)
- [Implementation Plan](./IMPLEMENTATION_PLAN.md)
- [Designs](./docs/designs/) (exported from [Stitch](https://stitch.google.com/projects/10601282457004177971))
- [DEPLOY.md](./DEPLOY.md): how I deployed it to Render, Vercel and Supabase

## ✨ Features (Must), all live
1. **Log in with roles:** customers and shop owners each get their own pages, and the API checks the role on every request
2. **Create a lay-by:** the owner enters the customer's email, item, price, deposit (at least 10%) and term (1 to 6 months), and sees the schedule before saving
3. **Customer view:** every lay-by with what's paid, the balance, the next due date, a progress bar, the schedule and the payment history
4. **Payments:** the customer uploads proof (photo or PDF, max 5 MB) to a private bucket. The owner records cash (confirmed straight away) and confirms or rejects slips with a reason. Only confirmed payments count, nobody can overpay, and a lay-by becomes *paid up* by itself
5. **Owner dashboard:** active, overdue, ready to collect, payments to review and total outstanding, all from the real database. Plus mark as collected, cancel with a reason, and filter / search the lay-by list

## 🌟 Signature features
- ✅ **Lay-by risk score:** Low / Medium / High badges so shops can act before a customer gives up. It's credit-risk logic in a pure, fully unit-tested function ([riskScore.ts](./server/src/services/riskScore.ts)), and customers never see their own score
- ✅ **One-tap WhatsApp reminders:** a `wa.me` link with a ready-made message: name, item, amount due, due date and balance
- 🔜 PDF receipts and QR lay-by slips, progress milestones, PWA and isiZulu / Sesotho (designed in Stitch, next on the plan)

## 🖼️ Screenshots
Taken from the **live site** with the test logins (`cd e2e && npm run screenshots`).

| | Mobile | Desktop |
|---|---|---|
| Landing | <img src="docs/screenshots/1-landing-mobile.png" width="220"> | <img src="docs/screenshots/1-landing-desktop.png" width="480"> |
| Owner dashboard | <img src="docs/screenshots/2-owner-dashboard-mobile.png" width="220"> | <img src="docs/screenshots/2-owner-dashboard-desktop.png" width="480"> |
| Create lay-by | <img src="docs/screenshots/3-create-layby-mobile.png" width="220"> | <img src="docs/screenshots/3-create-layby-desktop.png" width="480"> |
| Payments to review | <img src="docs/screenshots/4-payments-to-review-mobile.png" width="220"> | <img src="docs/screenshots/4-payments-to-review-desktop.png" width="480"> |
| Customer lay-bys | <img src="docs/screenshots/5-customer-laybys-mobile.png" width="220"> | <img src="docs/screenshots/5-customer-laybys-desktop.png" width="480"> |
| Lay-by detail | <img src="docs/screenshots/6-layby-detail-mobile.png" width="220"> | <img src="docs/screenshots/6-layby-detail-desktop.png" width="480"> |

## 🛠️ Tech stack
- **Frontend:** React, TypeScript, Vite, Tailwind CSS
- **Backend:** Node.js, Express, TypeScript
- **Database and auth:** Supabase (Postgres, Auth, Storage, Row Level Security)
- **Testing:** Vitest, React Testing Library, Supertest, Playwright (end-to-end), pgTAP (database)
- **CI:** GitHub Actions (lint, typecheck, test and build on every PR, plus database tests against a local Supabase)
- **Hosting:** Vercel (frontend), Render (backend), Supabase (database)

## 🏗️ Architecture
```
React (Vercel)  ──HTTPS──>  Express API (Render)  ──>  Supabase Postgres (RLS)
      │                            │
      └── Supabase Auth (JWT) ─────┘ verifies the token and role on every request
      │                            └──> Supabase Storage (signed links to proof files)
      └── uploads proof files straight to the private "proofs" bucket (RLS checks the folder)
```
Permissions are enforced twice on the backend: Express middleware checks the role, and Postgres Row Level Security makes sure customers only see their own lay-bys and shop owners only see their own shop's lay-bys.

**How a payment flows**
1. The customer's browser uploads the slip straight to the private `proofs` bucket at `<layby_id>/<file>`. A storage policy only lets them write into their own lay-by's folder.
2. The browser calls `POST /api/laybys/:id/payments` with the amount and the file path. The API checks the lay-by is theirs, the file really is in that folder, and the amount isn't more than what's owed. Then it saves a **pending** EFT payment.
3. The owner sees it under **Payments to review**. **View proof** asks the API for a link that works for 5 minutes. **Confirm** counts it towards the balance and marks the lay-by **paid up** when it reaches the price. **Reject** needs a reason, which the customer sees.

**Where the logic lives:** all the money rules are plain functions with no database calls, so they're easy to test: [laybyMath.ts](./server/src/services/laybyMath.ts) (schedule, balance, overdue), [paymentRules.ts](./server/src/services/paymentRules.ts) (no overpaying), [dashboard.ts](./server/src/services/dashboard.ts) (totals, collect / cancel rules) and [riskScore.ts](./server/src/services/riskScore.ts). The React app imports the same files for its live previews, so the browser and the server can never disagree. Every amount is worked out in cents, so R0,10 + R0,20 really is R0,30.

**API**
| Method | Endpoint | Who |
|---|---|---|
| GET | `/api/me` | anyone logged in |
| GET / POST | `/api/laybys` | customer (own) / owner (shop); creating is owner only |
| GET / PATCH | `/api/laybys/:id` | customer (own) or owner (shop); collect / cancel is owner only |
| POST | `/api/laybys/:id/payments` | customer (EFT + proof) or owner (cash) |
| GET | `/api/payments` | owner: slips waiting for review |
| GET | `/api/payments/:id/proof` | the lay-by's customer or owner: a 5-minute signed link |
| PATCH | `/api/payments/:id` | owner: confirm or reject |
| GET | `/api/dashboard` | owner: totals, high-risk count, needs attention |

## 🗄️ Data model and security
All tables live in the `public` schema in Supabase Postgres. The full SQL is in [the first migration](./supabase/migrations/20261123000000_init.sql). Money is stored as `numeric(12, 2)` in rands.

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "has"
    PROFILES ||--o{ SHOPS : "owns"
    SHOPS ||--o{ LAYBYS : "runs"
    PROFILES ||--o{ LAYBYS : "pays off (customer)"
    LAYBYS ||--o{ INSTALMENTS : "schedule"
    LAYBYS ||--o{ PAYMENTS : "receives"
    PROFILES ||--o{ PAYMENTS : "created by"
```

**profiles**: one row per user, made by a trigger when someone signs up
| Column | Notes |
|---|---|
| `id` | primary key, same id as `auth.users` (deleted with the user) |
| `email`, `full_name`, `phone` | contact details |
| `role` | `customer` or `owner` |

**shops**: every shop owner gets one when they sign up
| Column | Notes |
|---|---|
| `id` | primary key |
| `owner_id` | → `profiles.id` |
| `name`, `area` | shown to customers |

**laybys**: one item a customer is paying off at one shop
| Column | Notes |
|---|---|
| `id` | primary key |
| `shop_id` | → `shops.id` |
| `customer_id` | → `profiles.id` |
| `item_name`, `item_photo_path` | what is being bought |
| `price`, `deposit` | price above 0, deposit between 10% and 100% of the price |
| `term_months` | 1 to 6 |
| `status` | `active`, `completed` (paid up), `collected` or `cancelled` |
| `cancel_reason` | filled in when the owner cancels |

**instalments**: the payment schedule, one row per month
| Column | Notes |
|---|---|
| `id` | primary key |
| `layby_id` | → `laybys.id` |
| `seq` | 1, 2, 3... (unique per lay-by) |
| `due_date`, `amount` | when and how much |

**payments**: every payment, with its proof and review status
| Column | Notes |
|---|---|
| `id` | primary key |
| `layby_id` | → `laybys.id` |
| `amount` | above 0 |
| `method` | `deposit`, `cash` or `eft` |
| `status` | `pending`, `confirmed` or `rejected` (only confirmed counts) |
| `proof_path` | file in the `proofs` bucket, `<layby_id>/<file>` |
| `reject_reason`, `reviewed_at` | filled in when the owner reviews it |
| `created_by` | → `profiles.id` (who recorded it) |

Deleting a user, shop or lay-by also deletes everything that hangs off it (`on delete cascade`).

### Row Level Security rules
RLS is switched on for every table, so nobody sees a row unless a policy allows it. Every policy checks the logged-in user's id, so anonymous (logged out) users can read nothing. The Express API uses the service role key, which skips RLS, so these rules are a second line of defence behind the API's own checks.

- **profiles**
  - You can read and update your own profile, but only your name and phone. Your role and email can't be changed.
  - A shop owner can read the profiles of customers who have a lay-by at their shop.
  - Nobody can insert profiles directly: the sign-up trigger does it.
- **shops**
  - An owner can read and update their own shop.
  - A customer can read the shops where they have a lay-by.
  - Nobody can insert shops directly: the sign-up trigger does it.
- **laybys**
  - A customer can read their own lay-bys. They can't create, change or delete any.
  - An owner can read, create and update lay-bys at their own shop.
  - Updates can only touch `item_name`, `item_photo_path`, `status` and `cancel_reason`. The price, deposit, term and customer can never be changed.
- **instalments**
  - Anyone who can see the lay-by (its customer or its shop owner) can read its schedule.
  - Only the server creates instalments.
- **payments**
  - Anyone who can see the lay-by can read its payments.
  - A customer can only add a **pending EFT** payment to their **own** lay-by, recorded as themselves.
  - An owner can add **cash** or **deposit** payments to lay-bys at their own shop.
  - Only the shop owner can update (confirm or reject) a payment, and only `status`, `reject_reason` and `reviewed_at`. The amount and method can never be changed. Customers can't update payments at all.

### Helper functions
The policies use small `security definer` functions so they don't loop into each other:

| Function | Returns true when... |
|---|---|
| `owns_shop(shop)` | the logged-in user owns that shop |
| `can_see_layby(lay)` | the logged-in user is the lay-by's customer or its shop owner |
| `has_layby_at_shop(shop)` | the logged-in customer has a lay-by at that shop |
| `is_layby_customer(lay)` | the logged-in user is the lay-by's customer |
| `folder_layby_id(name)` | turns a file path like `<layby_id>/slip.jpg` into the lay-by id (or null if the folder isn't a valid id) |
| `handle_new_user()` | trigger on sign-up: creates the profile, and the shop for owners |

### The `proofs` storage bucket
- **Private** (no public links), max **5 MB**, only JPEG, PNG, WebP and PDF.
- Files are saved as `<layby_id>/<file name>`.
- **Upload:** only the lay-by's customer can upload into that lay-by's folder.
- **Read:** only the lay-by's customer and its shop owner can read files in that folder. Everyone else, including other customers, other shops and anonymous users, sees nothing.
- Nobody can change or delete a proof file once it's uploaded.

## 💻 Run it locally
```bash
git clone https://github.com/SIJABULILE-NCUBE/bit-by-bit.git
cd bit-by-bit

# backend
cd server
cp .env.example .env   # add your Supabase URL and keys
npm install
npm run seed   # optional: test logins + 3 demo lay-bys (safe to run again)
npm run dev

# frontend (new terminal)
cd client
cp .env.example .env
npm install
npm run dev
```

## 🧪 Run the tests
```bash
cd server && npm test   # API, permissions, lay-by maths, payments, dashboard, risk score
cd client && npm test   # pages, forms, money formatting, WhatsApp message

# database tests: prove the Row Level Security rules with pgTAP (needs Docker)
npx supabase start
npx supabase test db

# end-to-end: a real browser, the owner creates a lay-by and the customer sees it
cd e2e
npm install
npx playwright install chromium
npx playwright test                                                    # starts the API and app locally
E2E_BASE_URL=https://bit-by-bit-xpql.vercel.app npx playwright test    # or test the live site
```
CI (GitHub Actions) runs lint, typecheck, unit tests and the build for the client and the server on every PR.

**Database tests:** [rls.test.sql](./supabase/tests/database/rls.test.sql) has 40 pgTAP tests that log in as different users and prove that a customer can't see another customer's lay-bys, instalments or payments, nobody can see another shop's data, only the shop owner can confirm a payment, nobody can change a lay-by's price, a customer can't change its status, anonymous users read nothing, and proof files are only readable by that lay-by's customer and shop owner. CI starts a throwaway local Supabase and runs them on every PR. The end-to-end test makes (and then deletes) real data, so for now I run it by hand rather than in CI (see the known issues).

## ⚠️ Known issues
- **The first load can be slow:** the API is on Render's free plan, so it sleeps after about 15 minutes with no visits. The first request after that can take up to a minute while it wakes up. After that it's quick.
- **One Supabase project:** local development, the end-to-end test and the live site share one database, which is why the E2E test isn't in CI yet. Next step: a separate Supabase test project, so the E2E test can run in CI too.
- **Payments are proof-based:** customers pay by EFT or cash and upload a slip. There are no in-app card payments yet (PayFast / Ozow are on the Could list).
- **If saving fails after a slip upload,** the file stays in storage with no payment linked to it. The customer can just try again; it only uses a little storage.
- **The customer needs an account first:** the owner can only create a lay-by for an email that has already signed up as a customer.
- **Not built yet:** PDF receipts, QR slips, milestones, PWA and the language switch (see the signature features).

---
Built by **Sijabulile Ncube** · [GitHub](https://github.com/Sijabulile-Ncube) · [LinkedIn](https://linkedin.com/in/sijabulilemn)
