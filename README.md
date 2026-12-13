# ACE Surgicals Order App

A lightweight catalogue app for ACE Surgicals Ltd (RC 7117725, Kano) with search, category filters, a cart and WhatsApp checkout.

Customers browse 700+ medical, surgical and laboratory items with prices per unit, build an order and send it straight to the sales team on WhatsApp at **+234 907 760 0522**.

## What's in this repository

| File / folder | What it is |
|---|---|
| `index.html` | The app. One self-contained file: open it in a browser or host it on any website. |
| `photos/` | Product pictures, linked to item numbers in `source/photos.json`. |
| `source/` | Files used to rebuild `index.html` (template, built-in price list `catalog.json`, `photos.json`, logo, build scripts). |

## Features

- Search by name, description or catalogue number; filter by category; sort by name or price
- Cart with quantities, totals and customer details (name, phone, facility, delivery address, note)
- **Send order on WhatsApp**: opens a chat with +234 907 760 0522 with the order already typed
- **Send as a picture**: creates an order image to share through WhatsApp
- **Chat with us** button for general enquiries
- **Order code and "View official order" link** on every order, so staff can see the true order at official prices even if the WhatsApp text was edited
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

`node tests/smoke.js` (after `npm i playwright` and `npx playwright install chromium`) runs the main flow and checks each known problem: search, cart, WhatsApp message, the order checker, keyboard focus, price-feed failures and bad feed data. GitHub runs the same test, plus a check that `index.html` was rebuilt, after every push (see the **Actions** tab). A red cross on a commit means something broke.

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

**Important:** GitHub's rules don't allow GitHub Pages to host a site whose main purpose is selling, so this app should move to a host that allows business use (Cloudflare Pages or Netlify, both free, or the acesurgicalsltd.com hosting). It is a static folder, so moving it is just uploading the repository contents.

**GitHub Pages (current):** in this repository go to **Settings → Pages**, set **Source** to *Deploy from a branch*, choose `main` and `/ (root)`, then click **Save**. The app will be live at `https://anguschuks.github.io/ace-surgicals-order-app/`.

It can also be uploaded to `acesurgicalsltd.com` as-is, for example as `/order/index.html` with the `photos` folder beside it.

---

ACE Surgicals Ltd · 15/16 Post Office Rd, Fagge, Kano, Nigeria · +234 907 760 0522 · acesurgicalsltd@gmail.com
