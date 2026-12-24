# League Subscription Payments Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or
> superpowers:executing-plans to implement this plan task-by-task.

**Goal:** a manager pays for a Mantra application through monobank and the join becomes paid without an admin.

**Architecture:** one `JoinCharge` per join says what is owed; each monobank invoice is a `JoinPayment`.
Every bank status, whether pushed or polled, goes through `JoinPayments::StatusUpdater`, the only
code that lets the bank settle a charge.

**Tech stack:** Rails 8.1, Ruby 3.4.13, PostgreSQL, RestClient, HAML, RSpec + webmock.

**Spec:** `docs/superpowers/specs/2026-12-24-league-subscription-payments-design.md`

## Global constraints

- No commits or pushes: the user makes them.
- Never two rspec runs against one database. This branch uses `mantra_test_payments`.
- Money is integer kopecks; only `tournaments.subscription_price` is in hryvnias.
- UI text in both `en.yml` and `ua.yml`, then `bundle exec i18n export`.
- Bootstrap 4; no Ruby inside `:javascript`.
- With no monobank token the application flow behaves exactly as today.

## Review focus

1. Double click on "Pay" → one invoice (Task 4).
2. `processing` arriving after `success` → still paid (Task 4).
3. Editing the squad of an approved or old pending join → no status change, no new charge (Task 2).
4. Bank down while paying → a message, not a 500 (Task 5).
5. Admin changes the amount while the bank is processing → refused (Task 6).

### Task 1: Schema and models
**Files:** `db/migrate/20261224*`, `app/models/{join_charge,join_payment,join,tournament}.rb`, factories, model specs.
**Produces:** `JoinCharge#received_count`, `#overpaid?`, `#refund_due?`, `#free?`, `#open_payment`,
`#checking?`; scope `JoinCharge.refund_due`; `JoinPayment.unsettled`; `Join#charge`.
- [ ] Failing model specs: rejected + one success → refund due; pending + two successes → refund due;
  pending + manual + success → refund due; pending + one success → not; scope agrees with predicate.
- [ ] Migration, with prices by tournament code from the spec; models; green.

### Task 2: Quote and submission
**Files:** `app/services/join_charges/{quote,creator}.rb`, `app/services/joins/submitter.rb`, `app/controllers/auction_bids_controller.rb`.
**Produces:** `JoinCharges::Quote.call(join)` → `base_amount, amount, discount_kind, discount_percent`;
`JoinCharges::Creator.call(join)`; `Joins::Submitter.call(join)`.
- [ ] Quote specs at 600 ₴: newcomer 30000; demo, fanta or unfinished league still newcomer; veteran
  new to the tournament 48000; played it last season 60000; came back after a gap 48000.
- [ ] Submitter specs: initial → pending with charge; old pending → no charge; approved stays
  approved; no token, no price or fanta → no charge; refunded charge is re-quoted.

### Task 3: monobank client
**Files:** `app/services/monobank.rb`, `app/services/monobank/{client,webhook_verifier}.rb`.
**Produces:** `Monobank.enabled?`, `Monobank::Error`, `Client#create_invoice(**)`, `#invoice_status(id)`,
`#remove_invoice(id)`, `#public_key`; `WebhookVerifier.call(body, signature)` → Boolean.
- [ ] webmock specs for request bodies and errors; verifier specs with a real generated EC key: valid,
  tampered, garbage, rotated key, refetch throttled.

### Task 4: Payment lifecycle
**Files:** `app/services/join_payments/{invoice_opener,invoice_canceller,refresher,status_updater,syncer}.rb`,
`lib/tasks/payments.rake`, `config/schedule.rb`, notification kind `join_paid: 14`, `app/services/telegram_bot/join_paid_notifier.rb`.
- [ ] StatusUpdater: success pays and notifies once; replay is a no-op; older date ignored; processing
  after success ignored; reversed refunds; reversing one of two keeps it paid.
- [ ] InvoiceOpener: reuses, replaces expired, refuses while processing/paid/rejected.
- [ ] InvoiceCanceller: removed → true; bank processing → false. Syncer: one failure does not stop the rest.

### Task 5: Manager screens and webhook
**Files:** `app/controllers/{join_payments,joins}_controller.rb`, `app/controllers/api/monobank/webhooks_controller.rb`,
routes, `app/views/joins/*`, `app/helpers/join_payments_helper.rb`, `join.scss`, locales.
- [ ] Request specs: redirect to the bank; someone else's join refused; bank error → alert; webhook
  403 / 404 / 200; page shows amount or the old Telegram button.

### Task 6: Admin
**Files:** `app/services/join_charges/admin_updater.rb`, `app/controllers/manage/{joins,join_charges,tournaments}_controller.rb`, views, locales.
- [ ] Specs: change amount, free, mark paid, mark refunded, refused while processing, reject withdraws
  the invoice, payment filter, refund warning, tournament price.

### Task 7: Fees page, docs, whole suite
- [ ] Fees page from the database; backlog item reduced to what is left; full rspec, RuboCop; independent review.
