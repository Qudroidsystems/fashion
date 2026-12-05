# Fashion House — staff app

The Fashion House Management Platform (FHMP) on the phone, for owners, managers, designers, tailors,
cashiers and storekeepers. Flutter + GetX, talking to the platform's `/api/v1` (Sanctum token).

The interface follows Apple's Human Interface Guidelines: Cupertino widgets throughout, large titles that
collapse on scroll, inset grouped lists, system grouped backgrounds, the iOS type ramp, sheets and action
sheets, pull to refresh, swipe-back navigation, haptics, and automatic light / dark mode. iOS uses the system
font (SF Pro); Android uses Inter (SIL Open Font Licence, bundled in `assets/fonts`). The house's brand
colour from House settings becomes the app's tint when it is readable.

## What's in it

Tabs appear only for what the person's role may open.

| Tab / screen | What it does |
|---|---|
| **Today** | Money collected today + 14-day chart, owed, deposits held, open / due-this-week / late orders with the pipeline, your workroom tasks and today's fittings, orders due soon, workroom load per person, stock running low, follow-ups. Quick actions: new order, new customer, fittings, till. |
| **Customers** | Search, add (duplicate warning before saving, as on the website), edit, VIP and tags, call / WhatsApp / mail, measurements, orders, history, follow-ups. |
| **Measurements** | Take measurements from a template in inches or cm (fractions like `38 1/2` or `38½`), save a draft or submit; approve / send back; values and **changes since the last approved set** with flagged changes; send the customer a secure measurement link (share, WhatsApp, copy). |
| **Orders** | Open / ready / drafts / all. New order with made-to-measure styles (add-ons), ready-made items, services and charges; promised and event dates, rush, notes. Order page with a progress tracker, money (total, paid, balance, deposit), garments, workroom tasks, fittings, invoices and payments, history. Confirm, move along the flow, record payment (idempotent; duplicate-reference check), create & issue invoices, book fittings, add alterations, hand over, cancel. Quotations (create, accept into an order). |
| **Workroom** | My work / everyone / unassigned tasks, most urgent first. Task page: instructions, what it's waiting on, start / hold / done with optional photo or note, history with photos. Quality-check stages open the checklist (pass / fail per item). |
| **Fittings** | Week strip like Calendar; record outcome (attended / no-show, fits / alterations), move a fitting, open its order. |
| **Till** | Open a shift with a float, scan or type a barcode / SKU or browse, payments on orders, split tenders with change, receipt (share), blind close with the counted cash. Each basket has one `client_ref`, so a retried sale is saved once. |
| **Stock** | Items with free / on-hand / reserved / on order, by branch and roll, recent movements; stock counts by scan; purchase orders (send for approval, approve, receive). |
| **Weddings & projects** | Countdown list; project page with readiness ring, money, people grouped (paste a list), garments for a person or a whole group, milestones (publish to the client), updates with photos. |
| **Reports** | The 11 platform reports with period picker (today … all time, or chosen dates): cards, chart and tables. |
| **Online orders** (side menu, with a badge) | Orders from the house's shop website and orders reps take on WhatsApp, phone or Instagram, in the same lists as the web back office: needs action, to confirm, transfer receipts to check, to pack & send, on the way / pickup, unpaid card checkouts, delivered, cancelled. Order page: call or WhatsApp the customer, **send the order + how to pay on WhatsApp**, share or copy their order link, view the transfer receipt full screen and confirm or reject it, record payments (idempotent), change items / delivery fee / discount before confirming, confirm (creates the customer and a normal order, stock leaves the shelf), mark being prepared → sent (courier, tracking) or ready for pickup → delivered / collected (money on delivery), notes, cancel. **Take an order**: customer, items with live stock, pickup or delivery, payment method, discount, already paid?, confirm now. |
| **Shop products** | Take or choose product photos (up to 12, main photo, remove), show / hide in the shop, featured, badge, prices, “was” (sale) prices, cost (with *View costing*), sizes on/off. Also from Catalogue › product › Shop. |
| **More** | Notifications, account, measuring unit, change password, switch house, sign out. |

Badges for notifications and online orders refresh when the app comes back to the foreground and every 2 minutes while it is open.

## Run it

```bash
flutter pub get
flutter run --dart-define=API_URL=https://app.yourplatform.ng
```

Without `API_URL` the sign-in screen asks for the server address and remembers it. Against XAMPP on your
Mac use `http://10.0.2.2/fashion/public` from the Android emulator or `http://localhost/fashion/public` from the
iOS simulator (debug builds allow plain http). Other build settings:

| `--dart-define` | Default | |
|---|---|---|
| `API_URL` | *(ask)* | Platform address without `/api/v1` |
| `ALLOW_ADDRESS_CHANGE` | `true` | `false` hides "Server address" for a house's own build |
| `APP_NAME` | `Fashion House` | Shown on sign-in and in About |
| `TRUST_CERT_HOST` | *(none)* | **Debug builds only**: accept an untrusted HTTPS certificate from this one host (e.g. XAMPP with a self-signed certificate). Testers can also switch it on/off in the app — the sign-in screen offers it when a certificate fails, and More › About has the switch; it is remembered on the phone. Ignored in release builds; there is deliberately no server-side switch |
| `GOOGLE_WEB_CLIENT_ID` | *(none)* | Turns on **Continue with Google** — the platform's Web OAuth client id (`GOOGLE_CLIENT_ID`) |
| `GOOGLE_IOS_CLIENT_ID` | *(none)* | iOS OAuth client id (needed on iPhone) |

### Google sign-in / sign-up

People can sign in with Google, and new people can sign up and create their fashion house (free trial) right
in the app — the same rules as the website: a linked Google account or the same verified e-mail signs in;
anyone else gets an account only when the platform allows self sign-up (`TENANCY_SELF_SIGNUP=true`).

1. Google Cloud › APIs & services › Credentials (the same project as the website's Google sign-in):
   * **Android** OAuth client: package `ng.fashionhouse.app` + the SHA-1 of your signing key
     (`cd android && ./gradlew signingReport`; add the debug and the release SHA-1).
   * **iOS** OAuth client: bundle id `ng.fashionhouse.app`.
2. On the platform's `.env`: `GOOGLE_MOBILE_CLIENT_IDS=<android id>,<ios id>` (the Web id is always accepted), then
   `php artisan config:clear`.
3. iOS: add the iOS client id to `ios/Runner/Info.plist` — run
   `GOOGLE_IOS_CLIENT_ID=<ios id> zsh -il .claude_tmp/fhmp_app/google_ios_setup.command`, or add `GIDClientID` and a URL type
   with the *reversed* client id (`com.googleusercontent.apps.…`) by hand.
4. Build with `--dart-define=GOOGLE_WEB_CLIENT_ID=<web id> --dart-define=GOOGLE_IOS_CLIENT_ID=<ios id>`.

The house must be on a plan with **Staff mobile app** (`mobile_app`) — otherwise the API answers 402 and
the app says the feature isn't in the plan.

## Layout

```
lib/
  core/         api client (token, X-Tenant, Idempotency-Key, error envelope), storage, theme, formatting
  data/         JSON readers, every API call (repository.dart), server choice lists (lookups.dart)
  controllers/  session: sign-in, houses, permissions, unread count
  services/     photos (camera / library)
  widgets/      the design system: pages, sections, cells, pills, metrics, charts, dialogs, toasts
  screens/      auth, home, customers, measurements, orders, production, pos, inventory, projects, reports, more
```

## Platform endpoints used beyond the original API

`GET /dashboard`, `GET /staff`, `GET /fittings`, `GET/POST /notifications…`, `GET /quotations/{id}`, plus extra
fields on `GET /orders/{id}` (invoices, payments, fittings, risk, next statuses) and `GET /tenants/current`
(`lookups`). They ship with the platform's `fashion-foundation` branch; see its README.
