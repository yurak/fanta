# Payments page for admins and "My payments" for managers

Status: draft, waiting for approval. Builds on
[2026-12-24-league-subscription-payments-design.md](2026-12-24-league-subscription-payments-design.md).
Decisions marked **[call n]** were made while writing and have not been confirmed.

## Why

Payment state is only visible inside applications:

- An admin sees a badge per join in Manage → Joins, for the current season only. Total income, invoice
  numbers and the reasons for declined payments are stored but shown nowhere.
- A manager loses sight of a payment as soon as the application is approved and paid, because it leaves
  "My applications". A manager who paid and was then rejected sees nothing at all.

## Goals

- An admin answers "who paid, how much came in, who still owes, why did this payment fail" on one page.
- An admin finds the application behind an invoice number from the monobank cabinet.
- A manager sees what they have paid, in any season, and whether money is on its way back.

## Non-goals

Changing payments from the new page, refunds through the bank API, CSV export, charts, receipts, bank
commission (all amounts are gross), a `/api` endpoint, any change to how payments are processed.

## Approaches considered

1. **One row per application's charge, bank attempts listed inside it** (chosen). Covers every case:
   unpaid with no attempt yet, paid by hand, paid twice.
2. One row per monobank invoice. Mirrors the bank statement, but money taken by hand and applications
   nobody tried to pay have no invoice, so they would be missing.
3. More columns in Manage → Joins. No new page, but that list is split by application status and is a
   work queue; totals across statuses do not fit there.

## Admin page: `GET /manage/payments`

New `Manage::PaymentsController#index`, admins only, with a "Payments" item in the manage navigation
right after "Joins". Read-only: amounts, mark-paid and refunds stay in Manage → Joins **[call 1]**.

```
Payments
[Season 2026/2027 v] [All tournaments v] [Any state v] [User ID] [Email] [Manager or invoice no.] [Search] [Reset]

Received 14 400 ₴   |   Outstanding 3 000 ₴   |   Refunds due: 1

Date      Manager   Tournament  Application  Amount            State      Attempts
26/12/26  Andrii    England     Approved     300 ₴ (−50 %)     Paid       26/12 14:02 · 300 ₴ · Successful · 2612...
                                                                          26/12 13:58 · 300 ₴ · Declined: <reason> · 2611...
25/12/26  Olena     Italy       Pending      600 ₴             Paid       By hand
24/12/26  Maksym    Spain       Pending      480 ₴ (−20 %)     Not paid   —
```

### Rows

- One per `JoinCharge`, including free ones. Date is `paid_at`, or `created_at` while unpaid; newest
  first, `id` as the tie-breaker. 20 per page, like the rest of manage.
- State is the existing `charge_state` with the labels under `join.payment.state`.
- Attempts are all of the charge's `join_payments`, newest first: time, amount, status, invoice id, and
  `failure_reason` verbatim. The bank's seven statuses get translated labels. "By hand" is shown when
  `paid_manually`.
- The manager links to `manage_user_path`. For the current season, the application status links to
  `manage_joins_path(tab:, user_id:)`, where the actions are. Joins shows no other season, so there the
  status is plain text.

### Filters

- **Season**: defaults to the latest; lists seasons that have charges, plus the latest.
- **Tournament**: tournaments with charges in the selected season.
- **State**: the six values of `charge_state`. A row matches exactly when its badge shows that value.
- **User ID**: an exact id, as in Manage → Joins. Anything but a number is ignored.
- **Email**: part of the manager's email (case-insensitive).
- **Search**: part of the manager's name (case-insensitive), or an exact invoice id. Works together
  with the other filters.
- Unknown filter values are ignored. Paging keeps the filters.

### Totals

They follow season and tournament only, not state, user id, email or search **[call 2]**: otherwise "Outstanding" would
read 0 whenever "Paid" is selected.

- **Received**: the sum of successful `join_payments` plus the `amount` of charges with
  `paid_manually`. A double payment counts twice until refunded, because the money is on the account.
- **Outstanding**: the sum of `amount` over charges that are not paid and whose join is not rejected,
  including those the bank is still checking.
- **Refunds due**: the number of `JoinCharge.refund_due` charges, linking to this page with that state
  selected. The all-season warning in Manage → Joins stays.

## Manager block: "My payments" on `/joins`

Below "My applications", hidden when empty.

```
My payments
England · 2026/2027      26/12/26    300 ₴    Paid
Italy   · 2025/2026      02/09/25    600 ₴    Refunded
```

- The manager's own charges in all seasons where money was received or returned: `paid` or `refunded`
  with a non-zero amount, or anything with money currently received. Unpaid ones stay in
  "My applications", free ones are not payments. Newest `paid_at` first, no paging.
- The amount is everything currently received (so 1200 ₴ if 600 ₴ was paid twice), or the charge amount
  once it has all been returned.
- A refund that is due reads "Refund pending" rather than the admin's "Refund needed" **[call 3]**. This
  is also how a rejected manager learns that the money is coming back.
- No invoice numbers or decline reasons, and rows are not links.
- A paid application still under review appears in both blocks **[call 4]**: one shows the
  application, the other the money.

## Implementation constraints

- No migration. A new query object builds the admin list and totals; controllers stay thin.
- `charge_state` is Ruby in a helper and the filter needs SQL. Add one `JoinCharge` scope per state next
  to the existing `refund_due`, with a spec proving that scope and helper agree in every state.
- Compute the two parts of "Received" separately: joining payments to charges multiplies charge amounts.
- Preload payments, join, user, tournament, season, plus whatever each view needs. The number of queries must not
  grow with the number of rows.
- Both screens work without a monobank token: history does not depend on it.
- Bootstrap 4 classes, texts in both `en.yml` and `ua.yml`, then `bundle exec i18n export`.

## Known limits

- When money is returned and the manager applies again, the same charge is reused with a new price.
  The bank attempts stay visible to the admin, but the manager's block drops the old refund, and a
  refund made by hand survives only in the audit log. Keeping it would need a payments ledger.
- Money marked as received by hand has no record of its own, so its time is the charge's `paid_at`.

## Acceptance criteria

1. A guest or non-admin cannot open `/manage/payments`.
2. A charge with one declined and one successful attempt is one row showing both, with the reason.
3. An unpaid charge without attempts and a charge paid by hand are both listed.
4. With 300 ₴ paid online, 600 ₴ by hand, and 480 ₴ unpaid: Received is 900 ₴, Outstanding is 480 ₴.
5. A reversed payment is not in Received; an unpaid charge of a rejected join is not in Outstanding.
6. Two successful payments of 600 ₴ add 1200 ₴ to Received and one to Refunds due.
7. Each state filter returns exactly the rows with that badge; an exact invoice id finds its row.
8. A manager sees a paid charge after approval and from a past season, never anyone else's.
9. A manager who paid and was rejected sees "Refund pending"; without payments the block is absent.
10. Full rspec and RuboCop are green.
