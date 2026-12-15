# Locking down the `orders` collection (Firestore rules)

The Order Desk saves each customer order to Firestore `orders` without a login. That is needed
so customers don't have to sign in, but the current rule lets anyone write *anything* there.
The rule below still lets customers create orders, but only well-formed new ones:

- only the fields the app sends, with sensible sizes
- `status` must be `new` and `source` must be `order-desk`
- customers can't read, change or delete any order (staff only, as now)

Prices in a saved order are what the customer's screen showed. Always confirm the price
from the price list (or the staff order checker) before invoicing.

## How to apply it (Firebase console, about 3 minutes)

1. Open https://console.firebase.google.com, choose project **ace-quote-desk-ng**, then
   **Firestore Database > Rules**.
2. Inside `match /databases/{database}/documents { ... }`, paste this function once (for example just
   above your existing `match /orders/...` block):

```
    function isOrderDeskOrder(orderId) {
      let d = request.resource.data;
      return orderId.matches('^ord-[a-z0-9]{6,12}-[a-z0-9]{1,8}$')
        && d.keys().hasOnly(['customerName','phone','town','notes','items','total','source','status','createdAt'])
        && d.keys().hasAll(['customerName','phone','items','total','source','status','createdAt'])
        && d.customerName is string && d.customerName.size() >= 2 && d.customerName.size() <= 160
        && d.phone is string && d.phone.size() >= 7 && d.phone.size() <= 40
        && (!('town' in d) || (d.town is string && d.town.size() <= 100))
        && (!('notes' in d) || (d.notes is string && d.notes.size() <= 1000))
        && d.items is list && d.items.size() >= 1 && d.items.size() <= 150
        && d.total is number && d.total >= 0 && d.total <= 1000000000000
        && d.source == 'order-desk' && d.status == 'new'
        && d.createdAt is number;
    }
```

3. In your existing `match /orders/{...}` block, change the line that allows customers to create
   orders so it reads (keep your own staff check where it says STAFF_CHECK, exactly as it is now):

```
      allow create: if isOrderDeskOrder(orderId) || STAFF_CHECK;
```

   (If the block uses a different name than `orderId`, e.g. `{docId}`, use that name in both places.)
   Leave the read / update / delete lines for staff unchanged.

4. Click **Publish**. Then place one test order on the live site with the name "TEST" and delete it in
   the Quote Desk, to confirm orders still arrive.

## Not done yet (needs more setup)

- **Firebase App Check** (blocks scripts that aren't the real app) needs the Firebase web SDK and a
  reCAPTCHA key added to the app. Worth doing if fake orders ever appear.
- **New-order alerts** (email/SMS when an order arrives) need Cloud Functions, which require the
  pay-as-you-go Blaze plan. The Quote Desk already lists new orders.
