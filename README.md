# Fashion House Management Platform (FHMP)

Laravel 12 · Blade (Velzon theme) · MySQL · Spatie Permission (teams) · Sanctum API

This is the **platform foundation** (SRS roadmap phase 1): multi-tenant SaaS core,
users, roles and permissions, branches, settings, audit trail, and the `/api/v1`
base for the Flutter staff and customer apps. Business modules (CRM, measurements,
inventory, orders, POS, production, projects) are built on top of it.

## Setup (XAMPP)

```bash
composer update laravel/sanctum     # sanctum was in composer.json but not in composer.lock
composer install                   # also installs qrcode/barcode packages missing from vendor/
cp .env.example .env               # or edit your existing .env (see below)
php artisan key:generate           # only for a brand-new .env
# create an EMPTY MySQL database, e.g. fashion_house, and put it in DB_DATABASE
php artisan migrate --seed
php artisan storage:link
```

Sign in with `FHMP_ADMIN_EMAIL` / `FHMP_ADMIN_PASSWORD` (default
`admin@fashionhouse.test` / `password`) and change the password.

Run the tests: `php artisan test` (uses in-memory SQLite).

## Tenancy

| `.env`                     | Meaning |
|----------------------------|---------|
| `TENANCY_MODE=multi`       | SaaS: many fashion houses, house switcher, platform "Fashion Houses" screen, self sign-up (`TENANCY_SELF_SIGNUP`). |
| `TENANCY_MODE=single`      | One fashion house per installation (`TENANCY_DEFAULT_TENANT` slug). Same schema, so it can become SaaS later without migrations. |

How it works:

- `tenants` → `branches`, `tenant_memberships` (user ↔ house, status, home branch, owner flag).
- **Every request runs inside one tenant**, resolved from the user's *active membership*
  (`App\Http\Middleware\ResolveTenant` for web, `ResolveApiTenant` for the API with the
  optional `X-Tenant` header). Client-supplied tenant ids are never trusted (SRS FR-TEN-003).
- The tenant is resolved **before route-model binding**, so `/things/{thing}` can't load
  another house's record.
- Roles are per tenant (Spatie *teams*, `tenant_id`); permissions are global and listed in
  `App\Support\PermissionCatalog` with the default roles from SRS §9.
- `CurrentTenant::id()`, `CurrentTenant::get()`, `CurrentTenant::run($tenant, fn () => …)`.

### Adding a business module (pattern)

1. Migration: `tenant_id` foreign key + composite uniques, e.g. `unique(['tenant_id', 'customer_number'])`;
   money as integer minor units + `currency_code`.
2. Model: `use App\Models\Concerns\BelongsToTenant;` — reads are scoped, `tenant_id` is filled
   on create, and records can't move between tenants.
3. Permissions: add them to `PermissionCatalog::GROUPS` (+ default roles), then
   `php artisan fhmp:sync-permissions`.
4. Controller: `$this->middleware('permission:View customer')`, audit privileged actions with
   `AuditLogger::log('customer.merged', $model, $before, $after)`.
5. Routes: `routes/web.php` (and `routes/api.php` under the `api.tenant` group);
   menu item in `resources/views/layouts/partials/sidebar-menu.blade.php` (replace the "Soon" entry).
6. Tests: copy `tests/Feature/TenantIsolationTest.php` for the new resource.

## Modules built

| Module | Screens | Notes |
|--------|---------|-------|
| Customers (CRM) — SRS §5.3 | `/customers`, `/follow-ups` | Auto numbers (`CUS-00001`, format in House Settings), tags, VIP, style preferences, consent per channel/purpose, notes (sensitive notes need *View customer sensitive notes*), follow-ups, duplicate warning (phone/e-mail/name), merge, timeline, CSV export. Try it with `php artisan db:seed --class=DemoCustomersSeeder`. |
| Measurements — SRS §5.4/§5.5/§6.1/§6.5 | `/measurements`, `/measurement-templates`, `/measurement-parameters`, customer › Measurements tab, public `/m/{token}` | Starter kit (21 parameters, 5 published templates; `php artisan fhmp:measurement-kit` for existing houses). Values stored in **millimetres**, entered in inches or cm (½ and `38 1/2` accepted). Versioned templates (published versions are frozen; sessions keep their version). Draft → submitted → approved/sent back; approved sessions are read-only and corrected by a superseding session. Changes vs the last approved values are flagged (parameter threshold, else house setting, default 5%) and raise one review follow-up. Secure customer links: hashed 48-char token, expiry, revoke, 10-attempt lock, never show previous values, submissions wait for approval. Daily `fhmp:measurement-reviews` (07:00) reminds staff when approved measurements are older than the house's review interval (default 6 months) — requires the Laravel scheduler (`php artisan schedule:work` locally). |
| Styles & ready-made catalogue — SRS FR-MEA-006, FR-POS-007 | `/styles`, `/products`, `/catalogue/categories` | **Styles** (bespoke designs, `STY-00001`): category, audience, description, workroom technical notes, up to 12 pictures (first = cover), starting price + optional add-ons, estimated cost (only with *View costing*), lead time, typical fabric, and the measurement templates it needs. Every change is made on a draft; *Publish style* freezes it as a new version and pins the template versions live at that moment, so past orders stay reproducible. **Products** (ready-made, `PRD-00001`): one row per size/colour with price, cost, SKU (automatic if blank), barcode (scan, type or generate EAN-13), reorder level; optional link to the style it was made from. Stock quantities arrive with the Inventory module. Starter categories are created for every new house; demo data: `php artisan db:seed --class=DemoCatalogueSeeder`. Pictures are stored on the `public` disk, so run `php artisan storage:link` once. |
| Inventory & purchasing — SRS §5.6 | `/inventory`, `/purchase-orders`, `/goods-receipts`, `/stock-transfers`, `/stock-adjustments`, `/material-issues`, `/suppliers` | Stock items (fabric, trims, consumables, equipment, ready-made variants — created automatically for stock-tracked products — and **customer-owned material**, kept out of stock value). Locations are your branches. Fractional quantities with per-item precision; rolls / dye lots and **remnants**. Every change is a line in the **append-only stock ledger** (`stock_movements`); balances are a cache checked nightly by `php artisan fhmp:stock-reconcile` (`--fix` rebuilds them). Weighted-average costing. Purchase orders (draft → approval → part/fully received), direct receipts, transfers, reservations for jobs, material issues to production (uses the customer's reservation first, won't eat other jobs' reserved stock) and returns as remnants, adjustments / wastage / stock counts (only differences post) / opening balances. **Approval limits** in House settings: above them a second person must approve, unless nobody else in the house can (then self-approval is allowed and noted in the audit log). Low-stock alerts once per item and location until it recovers. Demo data: `php artisan db:seed --class=DemoInventorySeeder`. |
| Quotes, orders, invoices & payments — SRS §5.8 | `/quotations`, `/orders`, `/invoices`, `/payments`, customer › Orders tab | **Quotations** (sent → accepted becomes a confirmed order). **Orders** with garment lines: made-to-measure styles (version pinned, add-ons priced), ready-made items, services and charges; per-garment measurements, assignee and wearer; status flow draft → confirmed → in production ⇄ fitting → ready → delivered → closed (stage names can be renamed per house, `order_status_labels` setting), cancel/reopen with “Cancel order”. Changes after confirmation need a reason and are kept as **revisions**. **Materials** reserved per order (released on cancel), issued to the workroom from the order. All totals are calculated on the server in whole kobo; prices below the catalogue and discounts above the house limit need “Override price”. **Money**: invoices (deposit / balance / full / stand-alone; frozen once issued, voided not edited), payments with bank reference duplicate check, applied to invoices then orders, the rest kept as **customer credit**; refunds (never more than refundable, need approval) and reversals (bounced payments). Balances are derived from allocations — nothing is ever edited or deleted. Settings: usual deposit %, discount limit, refund approval limit, quotation validity. Demo data: `php artisan db:seed --class=DemoOrdersSeeder`. |
| Point of sale & online payments — SRS §5.9, FR-POS-001…007, §6.3 | `/pos` (till), `/pos/sales`, `/pos/shifts`; *Pay online* on orders and invoices; public `/pay/return` and `POST /webhooks/paystack/{house}` | **Till**: scan a barcode or type a name/SKU (Enter adds an exact match, F9 pays), tap products (live stock for the shift's branch), attach a customer, take **payments on orders** (deposits/balances) in the same basket. Split tenders (cash, card, transfer, mobile money); change only from cash; quick-cash buttons. Prices are set by the server; changing a price or discounting past the house limit needs *Override price*. Every sale carries a `client_ref`, so a retried or double-clicked sale is saved once (scenario 35); stock posts to the ledger in the same transaction. **Shifts**: open with a float; cash in/out with a reason; close with a **blind count** (cashiers see the expected cash only after closing; supervisors with *Void sale* always see it) — expected = float + cash taken − cash refunds + paid in − paid out, and a difference needs a reason. **Sales**: 80 mm printable receipts, void (while the shift is open; stock back, order payments reversed), part **returns** with refund by cash (from the refunder's drawer), card, transfer, mobile money or store credit, optional restock. **Paystack** (House settings › Online payments): keys stored encrypted; *Pay online* creates a link for an order/invoice balance; payments are confirmed only after verifying with Paystack (webhook signature checked, each event processed once — scenario 36), and `fhmp:verify-payments` (every 15 min) catches any the webhook missed. Set the webhook URL shown in settings in your Paystack dashboard. Demo stock for the till comes from `DemoInventorySeeder` (run after `DemoCatalogueSeeder`). |
| Production, fittings, quality & delivery — SRS §5.9, §6.2 | `/production` (board, *My work*), `/production/tasks/{id}`, `/fittings`, `/production/setup` (workflows & checklists), order › Production / Fittings panels, `/deliveries/{id}` | **Workflows** (Production › Workflows & checks): ordered stages with kind (work, fitting, quality check), hours (8 = one day), usual role, *waits for earlier stages*, customer visibility, standing instructions and a checklist for QC stages. A workflow applies to line kinds and optionally one style category; the most specific wins. Starter workflows (*Bespoke garment*: cutting → sewing → fitting → finishing → quality check; *Alteration / service*) and a *Final garment check* come with every new house (`php artisan fhmp:production-kit` for existing ones). **Planning** an order copies the stages into tasks per garment (editing a workflow later never changes planned work), with due dates worked back from the promise date over the house's working days. **Tasks**: start / hold / done / reopen, assignment (tailors work on their own or unassigned tasks; managers on any), priority, notes with photo evidence; every change is an append-only production event. Garment and order status follow the tasks (in production → fitting → ready) through the normal order transitions; an order can't be marked ready by hand while work is open. **Material** is issued from a task and tied to that garment. **Fittings**: book against a garment, reminders 24h and 2h before (configurable), moving or cancelling one cancels its old reminders (scenario 40); record attended / no-show and approved or alterations. **Alterations & rework** have reason, responsible party, cost treatment (a chargeable one is billed with an invoice line) and hold the fitting or check that found them until done. **Quality checks** use the stage's checklist; a fail creates rework for whoever last worked on the garment and notifies managers. **Handover** only for finished garments, by collection or delivery, with recipient, confirmation (signature, ID, code, photo) and, if the house allows release with a balance, the written terms. **Late-delivery risk** (`fhmp:delivery-risk` daily 07:15, and after each update): plain-language reasons (date passed, work left vs working days, overdue or unassigned tasks, overloaded people); managers and the order owner are told only when risk rises. Settings: working days, fitting reminder hours, open-task limit per person, release with balance. |
| Weddings, events & bulk projects — SRS §5.10, §6.4 | `/projects`, `/projects/{id}`, public `/t/{token}` (client progress page), order › project link | **Projects** (wedding, event, uniforms, corporate, group) with client, manager, event and hand-over dates, venue, contract amount and deposit. **People**: add one at a time or paste a list (`name, phone, role`), group them (Bridesmaids, Groomsmen…), and mark who **pays for themselves** (aso-ebi). **Garments** are order lines: the same garment can be added for a whole group at once; client-paid garments go on the project's main order, self-paying guests get their own order — both linked to the project, so invoices, payments, production, fittings, materials and handover all work as normal and **nothing is counted twice** (FR-PRJ-004). Each person gets a customer record when measured (matched by phone/e-mail), and their own approved measurements can be linked to their garment. *Confirm project* confirms its orders; garments added later become order revisions. **Milestones** (starter set per project type, dated back from the event) and **updates** with photos are staff-only until someone with *Publish project update* publishes them; the client is e-mailed (with consent). **Client progress page**: random 40-character link, optional expiry, can be switched off; shows only published milestones/updates and garment counts — no prices, notes or staff names (scenario 39). **Money & costs**: contract vs garment value, collected, still owed, deposit, payment schedule (worked out from what the client paid), budget lines, expenses with receipts, material issued at cost (automatically linked through the project's orders), margin. Tailors and designers see only projects they manage or have tasks on, never money. Demo: `php artisan db:seed --class=DemoProjectSeeder`. |
| House websites — public site per house | Settings › *Website*, Customers › *Website enquiries*; public `{slug}.SITES_DOMAIN`, preview `/s/{slug}`, own domain on Business | Each house switches on its own site: home (headline, tagline, hero picture, featured styles, about, how it works), **collection** (published styles marked *show in catalogue*, with add-ons and lead time), **ready to wear** (products in stock), **contact** with the house's branches, hours, WhatsApp button and socials; colours and logo come from House settings, prices can be hidden. Visitors' messages land in **Website enquiries** (staff with *Create customer* are notified) and become customers only when someone clicks *Make customer* (subject to the plan's customer limit). Spam guards: hidden field, too-fast-form check, 5 per hour per visitor. By plan: **Basic** — site + enquiries, “Made with …” footer; **Pro** — also fitting bookings and measurement requests, no platform branding; **Business** — also the house's own domain. A house that loses the feature keeps its settings; the site just goes offline. |
| Reports, dashboard & expenses — SRS §5.13 (FR-REP-001…006), FR-PRJ-007 | `/dashboard`, `/reports`, `/reports/{report}`, `/expenses`; API `GET /api/v1/reports`, `/api/v1/reports/{report}` | **Dashboard**: money collected today/this month with a 14-day chart, what is owed (and on garments already handed over), sales earned and deposits held, order pipeline, orders due this week and late, workroom load per person, stock running low, follow-ups — each block only for people allowed to see it. **11 reports**: Sales & money collected · Profit & loss (estimated) · Money owed (receivables, aged) · Expenses · Orders: pipeline & delivery · Best sellers · Stock value & material use · Workroom: workload & quality · Staff activity · Customers · Weddings & projects (budget, actual cost, collected, owed, margin, readiness). Filters: **any date range** (From/To boxes on every report, plus quick picks Today … Last year and *All time*, which starts at the house's first record; up to 10 years otherwise), branch, staff, category, stage. Money owed and Weddings & projects show balances as of now, and their dates choose which orders/invoices or events are included (default all time). **Print** opens the report as a PDF in a new tab for anyone who can see it; downloads need *Export reports*. **One definition per money figure** (`FinanceFacts`): *money collected* = received − refunds − bounced; *invoiced*; *sales earned* = orders when handed over + till sales net of returns + stand-alone invoices; *deposits held* = money paid toward unfinished orders; *cost of sales* = ready-made cost + materials issued to orders handed over; *expenses*; *estimated profit*. Screen, CSV, Excel (one sheet per table) and PDF (house logo/colour) are built from the same result, so they never disagree; every export is audit-logged. **Access**: *View reports* plus the report's own permission (money reports need *View financial reports*); *Export reports* to download; people with a home branch see only that branch unless they have *View all branches* (owners and Accountants by default). **Plans**: sales, money owed, expenses and orders reports on every plan, stock with stock control (Basic and up); the rest from Pro (*Full reports*); Excel/CSV need *Export*; PDF on every plan. **Expenses**: rent, salaries, power… with receipt upload; correctable on the day, then only voided with a reason, never deleted. **Weekly summary** every Monday 07:30 to owners and finance staff (`fhmp:weekly-summary`, switch off in House settings › Reports). Demo: `php artisan db:seed --class=DemoExpensesSeeder`. |

## Online store (e-commerce)

Each house's website is now also a full shop, built on the **Modave** template in `public/ecommerce_website` (CSS/JS/fonts are loaded from there; `store.css` and `store.js` are the shop's own additions). It lives at the same addresses as the website: `{slug}.SITES_DOMAIN`, `/s/{slug}`, or the house's own domain. In single-house mode, `STORE_SINGLE_ROOT=true` serves the site and shop at the root of `APP_URL` instead of the landing page.

**Setup**

```bash
php artisan migrate                 # store tables; also adds the "online_store" plan feature to plans that have "website"
php artisan fhmp:sync-permissions   # new "Online Store" permissions + the "Online Sales Rep" role for existing houses (the migration also tries this)
php artisan storage:link            # product pictures, banners and transfer receipts are on the public disk
php artisan schedule:work           # locally; in production the scheduler runs fhmp:store-expire every 15 minutes
php artisan db:seed --class=DemoStoreSeeder   # optional: demo products with pictures, zones, a coupon and a banner for the default house
```

Then, as the owner: **Settings › Website** (switch on) → **Online Store › Shop settings** (open the shop, payment methods, bank details, WhatsApp, delivery/pickup, policies) → **Products & pictures** (upload pictures, set prices and sale prices).

**Shoppers**: home (banners, categories, new/best/sale), shop with filters (category, size, colour, price, in stock, on sale) and sorting, product pages (gallery per colour, size/colour picker with live stock, “only N left”, reviews, share, *Order on WhatsApp*), slide-out basket, basket page with coupons and free-delivery progress, checkout (delivery by state with zone fees, or pickup at a branch), wishlist, accounts (orders, addresses, password reset), guest order tracking by number + phone/e-mail, and a private order page (link in e-mails and WhatsApp) to pay, upload a transfer receipt or cancel.

**Google sign-in for shoppers**: with `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` set (the same Google client as staff sign-in), the shop's *Sign in* and *Create an account* pages show *Continue with Google*. In Google Cloud › Credentials add a second authorised redirect URI: `{APP_URL}/shop-auth/google/callback`. Every house's shop (subdomain, `/s/{slug}` or own domain) goes through that one address and is sent back to its own shop with a one-time ticket that only works for that house and that browser. A Google sign-in with the e-mail of an existing shop account links to it; otherwise a new account is created for that house only.

**Paying**

| Method | How it works |
|--------|--------------|
| Paystack | House's own keys (House settings › Online payments). Hosted checkout; confirmed only after verifying with Paystack; the existing per-house Paystack webhook also confirms shop payments. |
| Stripe | House's keys in Shop settings (encrypted). Stripe Checkout; webhook `POST /webhooks/stripe/{house}` (signature checked, replay-safe); verified with Stripe before it counts. |
| Bank transfer | Bank details shown at checkout and on the order page; the customer uploads the receipt / reference; staff with *Confirm online payment* record it. |
| WhatsApp | The order is saved, then WhatsApp opens with the full order (items, sizes, prices, delivery, total, link) to the house's number. The rep sees it in **Online orders**, can change items, delivery fee or discount, confirm it, and use **Send to customer** to send the order + how to pay back on WhatsApp. Optional: push every new order to reps' phones with the WhatsApp Cloud API. |
| Pay on delivery | Staff record the money when handing over. |

**What happens to an order**: checkout freezes the lines and **reserves stock** at the shop's branch (card checkouts for `STORE_CARD_HOLD_HOURS`, others for `STORE_MANUAL_HOLD_DAYS`; unpaid ones are cancelled and released by `fhmp:store-expire`). When paid or confirmed by staff it becomes a normal **confirmed order** for a matched (phone → e-mail) or new **customer** (source *website* / *whatsapp*), the payment goes through **Payments** (receipt numbers, allocations), and the stock is **posted to the ledger as sold** (cost of sales in reports). *Mark as sent / ready for pickup / delivered* moves the order to ready and records a normal **handover**. Cancelling releases holds, puts sold stock back, and leaves money paid as the customer's credit to refund. Staff get in-app alerts (plus optional e-mail addresses); customers get e-mails at each step.

**Back office** (sidebar *Online Store*): overview (sales today/month, to confirm, receipts to check, best sellers, low stock), online orders with tabs, **Take a WhatsApp order**, products & pictures (up to 12 pictures each, drag to reorder, colour-tagged, prices, “was” prices, cost and margin with *View costing*, swatch colours, SEO, featured, badges), coupons (percent / amount / free delivery, limits, dates), delivery zones by state, homepage banners, review moderation, shoppers, shop settings.

**Back in stock**: on a sold-out size or colour the product page offers *Tell me* — the shopper leaves an e-mail (signed-in shoppers have it filled in). `fhmp:stock-alerts` (every 15 minutes) e-mails each one once when that size is available again at the shop's branch, with a link to stop the e-mails. *Products & pictures › product* shows how many are waiting per size and who (WhatsApp button when they left a number).

**Dashboard**: people with *View online orders* see an *Online store* card on the house dashboard — to confirm, receipts to check, to pack & send, today's orders and value, and the oldest orders waiting.

**Report**: *Reports › Online store* (needs *View online orders* and *View financial reports*) — value of orders placed, paid, average order, share of card checkouts completed, website vs staff-taken orders over time, by payment method, by source (website, WhatsApp, phone, Instagram…), best sellers, discount codes used and cancellation reasons.

**Permissions** (group *Online Store*): View online orders · Manage online orders · Confirm online payment · Manage store products · Manage online store · Moderate reviews. Defaults: Owner and Manager all; new **Online Sales Rep** role (orders, payments, customers); Cashier/Accountant view + confirm payments; Storekeeper view + manage orders. **Plan feature**: `online_store` (Basic and up by default).

## Subscriptions (multi-house mode)

Four starting plans — **Free** (20 customers, 2 staff, 1 branch), **Basic** (150 / 5 / 1), **Pro** (1,000 / 15 / 3) and **Business** (unlimited) — with placeholder prices (₦5,000 / ₦15,000 / ₦40,000 a month, yearly = 10 months). The platform super admin changes names, prices, limits (empty = unlimited) and features at **Platform › Plans**; changes apply straight away and show on the landing page's pricing section. `php artisan fhmp:billing-plans` re-adds missing starting plans.

- **Features by plan** (config `billing.route_features`): without a feature a screen opens **read-only** with an upgrade bar, and saving is refused; the staff mobile app (API) needs *Staff mobile app*. Locked menu items show a lock.
- **Limits** stop new customers, staff or branches past the plan's number; nothing is ever deleted or hidden.
- **New houses** get a 14-day Pro trial (`BILLING_TRIAL_PLAN`), then move to Free unless they pay. Houses that existed before subscriptions were added start on Business with no end date — set their real plan from **Platform › Fashion houses › Plan › Change** (you can also record an offline payment there).
- **Paying** (House settings › *Plan & billing*): Paystack checkout on **your platform account** (`PLATFORM_PAYSTACK_*`). Payments are verified with Paystack before they count; the card is saved for renewals. Upgrades start a new period today; downgrades wait for the end of the paid period; *Stop renewing* moves the house to Free at the period end.
- **Renewals** (`php artisan fhmp:billing`, hourly — needs the scheduler): charges the saved card; if it fails the house keeps its plan for `BILLING_GRACE_DAYS` (7), is retried daily and the owner is e-mailed, then it moves to Free. Owners are also warned 3 days before a trial ends.
- Paystack webhook for the platform account: `{APP_URL}/webhooks/billing/paystack` (signature-checked, replay-safe).
- Single-house mode (`TENANCY_MODE=single`) or `BILLING_ENABLED=false`: no plans, no limits.

## Push notifications (staff app)

Every in-app notification (the bell) is also pushed to the person's phones through Firebase Cloud Messaging, after the page responds. The push carries the screen to open (`type` + `id`, as in `/api/v1/notifications`) and the house's slug.

1. Firebase › Project settings › Service accounts › *Generate new private key*.
2. Save it as `storage/app/fcm-service-account.json` (not in git), or set `FCM_CREDENTIALS` to its path (or to the JSON itself).
3. `.env`: `FCM_ENABLED=true` (`FCM_PROJECT_ID` is optional — read from the key). Then `php artisan migrate` (`device_tokens`) and `php artisan config:clear`.

**Each person chooses** (Profile settings › Notifications on the website, or Account › *Choose alerts & quiet hours* in the app), per house, which kinds of alert reach their phone — online orders, enquiries, workroom, orders at risk, fittings & appointments, projects, stock, subscription & summaries — and quiet hours in the house's time zone (e.g. 22:00–07:00). The bell always keeps everything; only the phone push is skipped. The page also lists their phones, with *Remove* for an old or lost one. API: `GET/PATCH /api/v1/notification-settings` (`push.{topic}`, `quiet.enabled/from/to`; PATCH changes only what is sent).

Phones that uninstalled the app are forgotten automatically; a Firebase outage never affects the page. The app's own Firebase set-up is in its README.

## Sign in with Google

Set `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` (Google Cloud › APIs & services › Credentials › OAuth client, type *Web application*) and add `{APP_URL}/auth/google/callback` as an authorised redirect URI. The login and sign-up pages then show *Continue with Google*. Existing users (same Google account, or same Google-verified e-mail) are signed in; new people get an account and complete it at `/welcome` (their name, fashion house name, phone, city, currency, time zone), which creates their house on the trial. With `TENANCY_SELF_SIGNUP=false`, Google only signs in people who already have an account. No extra package is needed.

## House websites

```
SITES_DOMAIN=fashionhouse.ng          # houses live at {slug}.fashionhouse.ng; blank = subdomains off
SITES_CNAME_TARGET=sites.fashionhouse.ng   # shown to Business houses for their own domain (www)
SITES_SERVER_IP=203.0.113.10               # shown for the bare domain (A record)
```

- **DNS**: one wildcard record `*.fashionhouse.ng → this server` (and a wildcard TLS certificate, e.g. Let's Encrypt DNS challenge). In Apache/XAMPP add `ServerAlias *.fashionhouse.ng` to the virtual host. No per-house setup is needed.
- **Without DNS** (local or before go-live) every site works at `{APP_URL}/s/{slug}`; the Website settings screen links to it.
- The address is the house's slug, chosen in Settings › Website (lower-case letters, numbers and dashes; `www`, `app`, `admin`, `api`… are reserved, and so is the platform's own label when APP_URL is itself a subdomain of SITES_DOMAIN — e.g. APP_URL `erudite.demo.viteschools.ng` with SITES_DOMAIN `demo.viteschools.ng` reserves `erudite`).
- **Own domain** (Business plan): the house enters it in Settings › Website, points `www` (CNAME → `SITES_CNAME_TARGET`) or the bare domain (A → `SITES_SERVER_IP`) here, and presses *Check my domain*. It is served only once verified; the web server must accept that host too (a catch-all virtual host, plus a certificate for it).
- After changing these values run `php artisan optimize:clear` (routes depend on SITES_DOMAIN).

## Public landing page

`/` shows a public page to everyone (signed-in users see *Open dashboard*): what the platform does, the order-to-handover flow, weddings, and the staff mobile app. Settings in `.env`:

```
LANDING_BRAND="Fashion House Platform"
LANDING_ANDROID_URL=   # Play Store link or a direct .apk — empty shows “Coming soon”
LANDING_IOS_URL=       # App Store / TestFlight link
LANDING_APP_IS_DEMO=true
LANDING_CONTACT_EMAIL=
LANDING_CONTACT_PHONE=
```

*Set up your fashion house* appears only in multi-house mode with `TENANCY_SELF_SIGNUP=true`. Illustrations are inline SVG drawn for this page (no image files or licences); motion is skipped for people who prefer reduced motion.

## API v1

| Method | Endpoint | Notes |
|--------|----------|-------|
| POST | `/api/v1/auth/login` | `login` (email/username/phone), `password`, `device_name` → Bearer token + houses |
| GET  | `/api/v1/me` | user, houses, current house, roles, permissions |
| POST | `/api/v1/auth/logout` | revokes the current token |
| POST | `/api/v1/auth/password` | change password (revokes other devices) |
| GET  | `/api/v1/tenants` | houses the user can work in |
| GET  | `/api/v1/tenants/current` | settings + branches of the current house (`X-Tenant` optional) |
| GET/POST | `/api/v1/customers` | search (`q`) / create — 409 `possible_duplicate` unless `confirm_duplicate=true`; honours `Idempotency-Key` |
| GET/PATCH | `/api/v1/customers/{id}` | `{id}` = customer public id; PATCH is a partial update |
| GET  | `/api/v1/customers/{id}/timeline` | notes, follow-ups and changes |
| POST | `/api/v1/customers/{id}/follow-ups` | create a follow-up (`Idempotency-Key` supported) |
| GET  | `/api/v1/measurement-templates` | usable templates with their current version's parameters |
| GET/POST | `/api/v1/customers/{id}/measurement-sessions` | list / create. Body: `template_version_id`, `unit`, `values` keyed by code (`{"waist":"32","thigh":{"left":"22","right":"22 1/4"}}`), optional `submit=true` |
| GET/PATCH | `/api/v1/measurement-sessions/{id}` | `?unit=cm` for display; PATCH only for draft/sent-back (409 otherwise), only sent codes change |
| POST | `/api/v1/measurement-sessions/{id}/submit` · `/approve` · `/reject` (`reason`) | review workflow |
| GET  | `/api/v1/measurement-sessions/{id}/comparison` | per-value change vs last approved (`delta_mm`, `delta`, `delta_pct`, `flagged`) |
| POST | `/api/v1/customers/{id}/measurement-requests` · `/api/v1/measurement-requests/{id}/revoke` | create a customer link (URL returned once) / revoke it |
| GET/POST | `/api/v1/styles` | list (`q`, `category_id`, `status`) / create a style with its first draft |
| GET/PATCH | `/api/v1/styles/{id}` | live version + draft; PATCH edits the draft (`description`, `technical_notes`, `base_price`, `price_options[]`, `lead_time_days`, `fabric_*`, `template_ids[]`…) |
| POST | `/api/v1/styles/{id}/versions` · `/api/v1/styles/{id}/images` | start a new draft from the live version / upload pictures (multipart `images[]`) |
| POST | `/api/v1/style-versions/{id}/publish` | needs *Publish style*; freezes the version (`change_notes` optional) |
| GET  | `/api/v1/products` · `/api/v1/products/{id}` · `/api/v1/products/lookup?code=` | ready-made products and variants; lookup matches barcode, SKU or product code (for scanning) |
| GET  | `/api/v1/catalogue` | what customers may see: published styles and products switched on for the catalogue, never costs |
| GET/POST | `/api/v1/inventory-items` · GET `/api/v1/inventory-items/{id}` | `{id}` may be the public id, code or barcode; detail includes availability (on hand, reserved, free, on order) per location and lot |
| GET  | `/api/v1/stock-balances` · `/api/v1/stock-movements` | filter by `branch_id`, `item` |
| POST | `/api/v1/stock-transfers` · `/api/v1/stock-counts` · `/api/v1/material-issues` | lines use `item` (public id / code / barcode), optional `lot`, `quantity` or `counted_quantity`; send an `Idempotency-Key` so retries never post twice |
| GET  | `/api/v1/suppliers` · GET/POST `/api/v1/purchase-orders` · GET `/api/v1/purchase-orders/{id}` | create with `submit=true` to send for approval |
| POST | `/api/v1/purchase-orders/{id}/submit` · `/approve` · POST `/api/v1/goods-receipts` | receive against a PO (`purchase_order_id` + `purchase_order_line_id`) or directly (`branch_id` + `item`) |
| GET/POST | `/api/v1/quotations` · POST `/api/v1/quotations/{id}/accept` | lines: `{"kind":"bespoke","style":"STY-00001","options":["Hand beading"]}`, `{"kind":"ready_made","sku":"…"}`, `{"kind":"service","description":"…","unit_price":3000}`; `send=true` marks it sent |
| GET/POST | `/api/v1/orders` · GET/PATCH `/api/v1/orders/{id}` | `status=open` filter; `confirm=true` on create; PATCH a confirmed order needs `revision_reason` |
| POST | `/api/v1/orders/{id}/status-events` · `/api/v1/orders/{id}/cancel` | move along the status flow / cancel with `reason` |
| POST | `/api/v1/invoices` · `/api/v1/invoices/{id}/issue` | `order_id`, `kind` deposit / balance / full, optional `amount`, `issue=true` |
| POST | `/api/v1/payments` · `/api/v1/payments/{id}/allocate` · `/api/v1/payments/{id}/refund` | send an `Idempotency-Key`; apply to `order_id` / `invoice_id` or `auto_apply`; refunds wait for approval |
| GET  | `/api/v1/pos/shifts/current` | your open shift (or `null`) with today's takings |
| POST | `/api/v1/pos/shifts/open` · `/api/v1/pos/shifts/{id}/close` | `opening_float`, optional `branch` (code) / `counted_cash`, `variance_reason` |
| POST | `/api/v1/pos/sales` · GET `/api/v1/pos/sales/{id}` | `client_ref` (generate once per basket and reuse on retry — a replay returns the same sale with `replayed:true`), optional `customer`, lines `{"sku":"…","quantity":1}` or `{"order":"ORD-…","amount":25000}`, tenders `{"method":"cash","amount":20000}` |
| GET  | `/api/v1/production/tasks` · GET `/api/v1/production/tasks/{id}` | `who=mine` (default for tailors) / `all` / `unassigned`, `status`, `order`; detail includes history, checklist (QC) and what it is waiting on |
| POST | `/api/v1/production/tasks/{id}/events` | `type` start / hold / complete / note, `note`, optional `evidence` image (multipart) |
| POST | `/api/v1/fittings` · `/api/v1/fittings/{id}/record` | book: `order` (or `customer`), `line`, `scheduled_at` (house time); record: `status` attended / no_show, `outcome` approved / alterations, `alterations[]` |
| POST | `/api/v1/quality-checks` · `/api/v1/alteration-tasks` · `/api/v1/deliveries` | QC: `task`, `answers[]` `{passed, note}`; alteration: `order`, `line`, `name`, `reason`, `responsible_party`, `cost_treatment`; handover: `order`, `lines[]`, `method`, `recipient_name`, `confirmation` |
| GET/POST | `/api/v1/projects` · GET `/api/v1/projects/{id}` | create with `customer` (public id or number), `type`, dates, `contract_amount`; detail includes people, garments, milestones, and money/costs when allowed |
| POST | `/api/v1/projects/{id}/participants` · `/garments` · `/milestones` · `/milestones/{mid}/publish` · `/updates` | participants one at a time or `people: [...]`; garments `{participants:[ids], style\|sku\|description, options, quantity}`; updates `publish=true` needs *Publish project update* |
| GET  | `/api/v1/public/project-tracking/{token}` | no login — the client's view: published milestones and updates, garment counts |
| GET  | `/api/v1/dashboard` | staff-app home: money (collected today/month, 14-day chart, owed, deposits, earned), orders (open, due this week, late, pipeline, due soon), my work, fittings today, workroom load, low stock, my follow-ups — same permissions, plan and branch limits as the web dashboard |
| GET  | `/api/v1/staff` | people in the house (id, name, job title, roles) for assigning fittings and work |
| GET  | `/api/v1/fittings` | `from`, `to` (house dates, max 62 days), optional `status` (comma list); moved/cancelled ones hidden by default. `POST /fittings` also takes `reschedule` = a booked fitting's id to move it |
| GET/POST | `/api/v1/notifications` · `/notifications/{id}/read` · `/notifications/read-all` | the current house's bell; `meta.unread`; each item has a `target` (`order` / `shop_order` / `customer` / `task` / `item` + id) when its link points at one |
| POST | `/api/v1/devices` (`token`, `platform`, `device_name`, `app_version`) · `/devices/remove` (`token`) · `/devices/test` | the staff app registers its push token after sign-in (no house needed) and removes it on sign-out; answers `push: true/false`; `test` pushes a test message to the person's phones (`phones`, `sent`) |
| GET  | `/api/v1/quotations/{id}` | one quotation with its lines |
| GET  | `/api/v1/store/summary` · `/store/meta` · `/store/variants?q=` / `?code=` | online store: counts per list and shop open?; choices for taking an order; sizes/colours with price, barcode and free stock (`code` = exact barcode or SKU, for scanning) |
| GET/POST | `/api/v1/store/orders` (`tab`, `q`) · GET `/store/orders/{id}` | online and WhatsApp orders; POST takes an order (`Idempotency-Key`); detail has items, money, delivery, receipt, history, `next_statuses`, `can`, and the WhatsApp message/link for the customer |
| POST | `/api/v1/store/orders/{id}/accept` · `/revise` · `/payments` · `/reject-proof` · `/advance` · `/cancel` · `/notes` | same rules and permissions as Online Store on the web |
| GET/PATCH | `/api/v1/store/products` (`show` = all/shop/hidden/no_pictures) · `/store/products/{id}` | shop photos and prices; PATCH `show_in_catalogue`, `is_featured`, `badge`, `variants[]` (`price`, `compare_at_price`, `cost_price` with *View costing*, `is_active`) |
| POST/DELETE | `/api/v1/store/products/{id}/images` (multipart `images[]`) · `/images/sort` · `/images/{image}/cover` · DELETE `/images/{image}` | product photos from the phone |

`GET /api/v1/orders/{id}` also returns `next_statuses`, `can_cancel`, `risk_level`, `risk_reasons`, notes, `fittings` and (with *View payment*) `invoices` and `payments`. `GET /api/v1/tenants/current` returns `lookups` (payment methods, handover confirmations, alteration parties and cost treatments, project and item types, order status labels and transitions) so the app never guesses the server's codes. Measurement values carry their `label`. The staff app lives in the Flutter project `fhmp_staff`.

Errors: `{ success:false, code, message, field_errors?, correlation_id }`. Every response
carries `X-Request-Id`.

## What was removed

All school-management code (students, classes, results, exams, CBT, timetable, LMS,
payroll, accounting, website, parent portal…). It is still on the `main` branch.
