# ACE Surgicals Order App

A lightweight catalogue app for ACE Surgicals Ltd (RC 7117725, Kano) with search, category filters, a cart and WhatsApp checkout.

Customers browse 700+ medical, surgical and laboratory items with prices per unit, build an order and send it straight to the sales team on WhatsApp at **+234 907 760 0522**.

## What's in this repository

| File / folder | What it is |
|---|---|
| `index.html` | The app. One self-contained file: open it in a browser or host it on any website. |
| `photos/` | Product pictures, linked to item numbers in `source/photos.json`. |
| `fonts/` | The two typefaces (Archivo, IBM Plex Sans), served from this site so the page doesn't wait on Google. SIL Open Font License, see the `OFL-*.txt` files. |
| `manifest.webmanifest`, `icon-*.png` | Lets customers add the app to their phone's home screen. |
| `docs/` | How-tos, e.g. locking down saved orders in Firestore. |
| `source/` | Files used to rebuild `index.html` (template, built-in price list `catalog.json`, `photos.json`, logo, build scripts). |

## Features

- Search by name, description or catalogue number; filter by category; sort by name or price. Search understands everyday words ("bp machine", "sugar machine", "drip"), plurals and small typos ("oxgen"). Add more everyday words to `PHRASES` and `SYN` in `source/template.html`.
- Cart with quantities, totals and customer details (name, phone, facility, delivery address, note)
- **Send order on WhatsApp**: opens a chat with +234 907 760 0522 with the order already typed
- **Send as a picture**: creates an order image to share through WhatsApp
- **Chat with us** button for general enquiries
- **Order code and "View official order" link** on every order, so staff can see the true order at official prices even if the WhatsApp text was edited
- **Saved orders**: when a customer taps Send, Copy or Send as picture, the order (name, phone, address, note, items, estimated total, order code) is also saved to the Quote Desk (Firestore `orders`, status `new`). Customers are told this under the form. Customers can't read saved orders. Prices in a saved order are what the customer saw: always confirm against the price list. See `docs/firestore-orders-rule.md` to tighten what can be saved.
- **Photo changes from the Quote Desk**: a photo set or removed for an item in the Quote Desk (Firestore `catalog_photos`) replaces the card photo here.
- **Staff: check an order** (footer link, or add `#verify` to the address): paste a WhatsApp order to check it against the price list. It shows whether the message was edited after it was made. It can't prove who made it, so confirm large orders with the customer.

## Where the prices come from

There is one price list for everything: **GOODS PRICE LIST in QUOTES.xlsx**, kept through ACE Quote Desk on the office PC.

- ACE Quote Desk publishes a public copy of it (item number, category, product, description, selling price, stock) to the ACE cloud whenever the price list changes. Costs, sources and quotes never leave the PC.
- This app reads that public copy when it opens, so price changes show here within a minute or two.
- If the public copy can't be reached within 12 seconds, the app uses its built-in copy (`source/catalog.json`) and tells customers they're seeing saved prices.
- If a price changes while something is in a customer's order, the order is updated and the customer sees what changed.

To change what customers see, change GOODS PRICE LIST (in Excel or in ACE Quote Desk):

- **Price:** change the cost. The selling price shown here is cost + 25%, the same as column E.
- **Hide an item:** set its **Online** column to `No`.
- **Out of stock:** set **Online** to `Out of stock`. The item still shows, but customers can't add it to an order; the button asks you on WhatsApp instead. If it was already in a customer's order, it's removed and the customer is told why.
- **New item:** add it in ACE Quote Desk (it gets the next item code automatically). An item without an item code doesn't show here.

Item numbers on the cards (No. 1001, No. 1002 ...) are the item codes in the price list without "ACE-" (No. 1031 = ACE-1031). They never change, so order codes stay valid.

### Testing

`node tests/smoke.js` (after `npm i playwright` and `npx playwright install chromium`) runs the main flow and checks each known problem: search (including typos and everyday words), cart, WhatsApp message, the order checker, keyboard focus, price-feed failures, bad feed data, saved orders, photo changes and the toast position. No real order is ever saved by the test. GitHub runs the same test, plus a check that `index.html` was rebuilt, after every push (see the **Actions** tab). A red cross on a commit means something broke.

**Live site check:** every hour GitHub also checks the live site (`.github/workflows/uptime.yml`): the page loads, shows only +234 907 760 0522, and the live price list can be read. If it fails, GitHub emails the repository owner. GitHub pauses hourly checks after 60 days without changes to the repository; switch it back on under **Actions → Live site check**.

### Refresh the built-in copy (optional)

`python3 source/build.py --refresh` (or on Windows: `powershell -ExecutionPolicy Bypass -File source/build.ps1 -Refresh`) downloads the live list into `source/catalog.json` and rebuilds `index.html`. Do this now and then, or after adding photos.

## Photos

Photos live in the `photos/` folder. `source/photos.json` links each item number to its photo, for example `"1031": "016-air-purifier.jpg"`. To add one: put the picture in `photos/`, add a line to `photos.json`, then rebuild (see above).

Square or 4:3 pictures on a white background look best. Items without a photo show an illustration.

## Settings

Near the top of the script in `index.html`:

| Setting | Purpose |
|---|---|
| `CATALOG_URL` | The public price list published by ACE Quote Desk |
| `PHOTO_FOLDER` | Folder for photo file names (default `photos/`) |
| `WA_NUMBER` | WhatsApp number orders go to (`2349077600522`) |
| `APP_URL` | Address used in "View official order" links; leave empty to use the address the app is opened from |

## Hosting

The app lives at **https://order.acesurgicals.com**, on Firebase Hosting in the same Firebase project as the price list and orders (`ace-quote-desk-ng`, hosting site `ace-surgicals-order-desk`, also reachable at https://ace-surgicals-order-desk.web.app). Firebase's free Spark plan allows commercial sites, shows no badge, and allows about 360 MB of downloads a day; the page itself is about 300 KB.

- Every push to `main` runs the checks in `.github/workflows/check.yml`; only if they pass is the app published to Firebase (the `deploy` job). A red cross means nothing was published.
- `firebase.json` lists what is published (not `source/`, `tests/`, `docs/`) and sets the security headers and caching. Fonts are cached for a year: if you ever replace a font file, give it a new name.
- To undo a bad change, revert the commit on GitHub; the fix is published automatically. Firebase console → Hosting → release history also has a one-click rollback.
- GitHub Pages must stay switched off for this repository: GitHub's rules don't allow sites that are mainly for taking orders.
- The old Netlify copy (https://ace-surgicals-order-desk.netlify.app) is kept for a few weeks after the move, then deleted. `netlify.toml` can be deleted with it.

### One-time setup (done once by the account owner)

1. **Create the hosting site.** Firebase console → project *ace-quote-desk-ng* → Hosting → *Get started* (skip the install steps) → *Add another site* → site ID `ace-surgicals-order-desk`.
2. **Give GitHub permission to publish.** On the office PC, in a terminal inside a copy of this repository: `npx firebase-tools login`, then `npx firebase-tools init hosting:github` and answer: repository `anguschuks/ace-surgicals-order-app`; *no* to a build script; *no* to deploying on merge (the `check.yml` workflow already does it); *no* to overwriting `firebase.json`. This creates a publish-only service account and saves its key in GitHub as the secret `FIREBASE_SERVICE_ACCOUNT_ACE_QUOTE_DESK_NG`. Delete any new workflow file it adds under `.github/workflows/` other than `check.yml` and `uptime.yml`.
3. **Publish.** GitHub → Actions → *Check app* → *Run workflow* (or push any change).
4. **Domain.** Firebase console → Hosting → site `ace-surgicals-order-desk` → *Add custom domain* → `order.acesurgicals.com`. Copy the records it shows (usually a TXT record and an A record) into GoDaddy → acesurgicals.com → DNS, with name `order`. Firebase issues the HTTPS certificate itself, usually within an hour.

---

ACE Surgicals Ltd · 15/16 Post Office Rd, Fagge, Kano, Nigeria · +234 907 760 0522 · acesurgicalsltd@gmail.com
