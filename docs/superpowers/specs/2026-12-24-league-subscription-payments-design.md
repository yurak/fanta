# Online payment of the season subscription (monobank)

Product spec (Ukrainian, for the product owner):
https://claude.ai/artifact/Qyuz6fPCP9SgMiDEquhVr6. This document takes every *recommended* answer from
it as the decision; the product owner has not confirmed them yet, so each one is kept in a single
place in the code (marked **[PO n]**, n = question number).

## Why

After a manager applies for a Mantra tournament the site sends them to Telegram. An admin quotes a
price, works out the discount, checks a bank transfer by hand and only then approves the join. The
app stores neither the amount nor the fact of payment.

Goal: from application to "Paid" without an admin. The admin only picks the league.

Non-goals (v1): fanta leagues, coupons, referral and extra-league discounts, automatic league
assignment, refunds from our UI, a user balance, reminders or expiry of unpaid joins **[PO 6]**.

## Approaches considered

1. **One charge per join, bank attempts hang off it** (chosen). Answers "what is owed for this join
   and is it covered". A coupon later is one more discount kind.
2. A full ledger with a derived user balance (docs/BACKLOG.md). Needed only for credit carried
   between joins, which nobody asked for.
3. A `paid` flag and an invoice id on `joins`. Cannot represent a second attempt, a double payment
   or a refund.

## Data

`tournaments.subscription_price` — integer, whole hryvnias, nullable. Null = no online payment
**[PO 4]**. The migration fills in what the fees page says today: 600 for england, italy, germany,
spain; 500 for france, britain, netherlands, belgium, portugal, usa, poland, brazil, turkey,
england_3, saudi, europe. (`europe` is a fanta tournament: listed on the page, never charged.)

`join_charges` — one per join (unique). `base_amount` and `amount` in kopecks, `discount_kind`
(none / newcomer / new_tournament / manual), `discount_percent`, `status` (unpaid / paid /
refunded), `paid_manually`, `paid_at`.

`join_payments` — one per monobank invoice. `invoice_id` (unique), `page_url`, `amount`, `status`
(monobank's own names), `expires_at`, `bank_modified_at`, `failure_reason`.

"Refund needed" and "paid twice" are derived from these rows, never stored.

## Rules

- **When a charge appears.** When a join goes from initial/rejected to pending, if the tournament is
  Mantra, has a price, and a monobank token is configured. An application that was already pending
  before launch never gets one by itself **[PO 8]**. Adding the token is therefore the launch switch.
- **The amount is fixed then.** Editing the squad or changing the tournament price does not move it.
- **Discounts do not add up.** Newcomer −50 %: no archived, non-demo Mantra league in their results
  **[PO 1]**, on every join until then **[PO 2]**. Otherwise −20 % if they have no result in this
  tournament in the previous season **[PO 3]**. History is read from `results`, not `teams.league`,
  because a team is reused and its league is overwritten each season.
- **Paid** comes only from a bank status fetched or signed by monobank, or from an admin.
- An approved join never falls back to pending when its squad is edited.
- **Admin** may, before payment, change the amount (0 = free, counts as paid), or mark the join paid.
  Either one first withdraws the open invoice. If the bank is already processing it, the change is
  refused. An unpaid join can be approved after a confirmation **[PO 5]**.
- **Refunds** are made in the monobank cabinet **[PO 7]**; `reversed` turns the charge into refunded.
  A manual payment has no bank side, so the admin marks its refund.
- A refunded charge is owed again while the join is not rejected, and is re-quoted if the manager
  applies again. A full refund is `reversed`, or `success` with `finalAmount` 0. Partial refunds are
  not tracked.
- An approved but unpaid join stays in "My applications" until paid.

## Bank integration

- `POST /api/merchant/invoice/create`, UAH, debit, valid 24 h, with `redirectUrl` and `webHookUrl`.
- An open unexpired invoice is reused; the charge row is locked while one is created, so a double
  click cannot open two.
- Webhook `POST /api/monobank/webhooks`: `X-Sign` is ECDSA/SHA-256 over the raw body. The public key
  is cached; on a mismatch it is refetched, at most once a minute, so that forged calls cannot make
  us hammer the bank.
- Updates apply in `modifiedDate` order and are idempotent. After `success` only `reversed` counts.
- Webhooks get lost and are not sent for expiry, so `payments:sync` polls every 5 minutes: open
  invoices, plus successful ones that await a refund. `payments:sync_refunds` rechecks all successes
  of the last 6 months once a day. Returning from the bank also polls once.
- Token: `credentials.<env>.monobank.token`, or `MONOBANK_TOKEN`. Never in `.env`: it is tracked.

## Screens

- After applying: price, discount, amount to pay, "Pay with monobank". States: to pay, checking,
  failed, paid, free. No charge = today's Telegram screen, untouched.
- "My applications": payment state and a link to pay.
- Manage → Joins: amount, discount and state per join; paid/unpaid filter; amount and mark-paid
  form; a Rejected tab; a warning list of refunds due and double payments across all seasons.
- Fees page: prices and tournaments come from the database.
- Telegram message when the bank confirms a payment.

## Before launch (not code)

Acquiring contract and its fee **[PO 9]**, fiscal receipts **[PO 10]**. If a cash register is
connected in monobank, `merchantPaymInfo.basketOrder` becomes mandatory and must be added.
