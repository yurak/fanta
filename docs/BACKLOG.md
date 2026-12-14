# Feature Backlog

> Portable backlog kept in the repo so Claude Code can work with it on any machine after `git clone`.

## Prioritized (has a plan)

1. **Platform Upgrade** — see [RUBY_RAILS_UPGRADE_PLAN.md](RUBY_RAILS_UPGRADE_PLAN.md)
   Rails 8.1.4 and Ruby 3.4.13 are live on production (2026-11-24), Passenger is on 6.2.2
   (2026-11-28), and the Rails 8.1 framework defaults went live 2026-12-14 — `load_defaults` is on
   8.1 and the checklist initializer is gone, so the framework side of the upgrade is finished.
   What is left is Node 20.10 → 24 and Ubuntu 22.04 → 24.04; Node 20 went out of support
   2026-04-30. Do Node first and the OS last, by replacing the instance rather than upgrading it in
   place: the box holds only 125 M of real state, and its 16 G disk has 4.0 G free (3.0 G before the
   stale bundles went on 2026-12-13), which is still no place to attempt a release upgrade.

2. **Viewport Migration** (mobile-first)
   8 stages, not started. Scope: legacy haml on the `application` layout (React pages are already device-width).

3. **Token auth + Flutter app v1** — see [MOBILE_APP_PLAN.md](MOBILE_APP_PLAN.md)
   Not started. `devise-jwt` + closing the anonymous `/api` (the two are one edit), then a read-only
   companion app on the endpoints that already exist. Closing the API puts `/players` behind login.

4. **Dark theme** — see [DARK_THEME_PLAN.md](DARK_THEME_PLAN.md)
   Phase 1 done (2026-10-09): `_theme.scss` carries 26 role-named tokens at `:root` plus a
   `[data-theme="dark"]` override, imported by the manifest both layouts load. Inert so far — no
   rule consumes them and nothing sets the attribute. Remaining: tokenize the styles (the real cost
   is ~450 occurrences where a dominant hex appears in a minority role and a human must pick the
   token), then the cookie + switcher, then icons/shadows/QA. Client-facing only (public pages +
   SPA; not manage/admin/email). ~3.5–6.5 days, several PRs.

**Core-loop React migration (items 5–9, do in this order).** API-first each time (JSON endpoints
reused by the mobile app); ship behind SPA routes with HAML fallback + a parity cutover; retire HAML
and drop the page from Viewport Migration once verified. Read-mostly pages (match/team/tour) are
lower-risk early wins; the write-critical/real-time ones (lineup, auction) bookend the sequence.

5. **Lineup builder → React (API-first)** — see [LINEUP_BUILDER_REACT_PLAN.md](LINEUP_BUILDER_REACT_PLAN.md)
   Not started. Rewrite the lineup create/edit page (today a ~350-line inline jQuery block in HAML)
   as a React feature. API-first: JSON endpoints for candidates + save (`Lineups::Validator` shared),
   then the React builder, then a parity cutover. Multi-week epic; overlaps the token-auth/`/api` item.
   Proves the API-first pattern for the rest of the sequence.

6. **Match page → React** — see [MATCH_PAGE_REACT_PLAN.md](MATCH_PAGE_REACT_PLAN.md)
   Not started. Read-mostly, high-frequency → best value/effort. Home for the *"Player form on the
   match page"* item (reuse the form-strip component). ~1 week, low regression risk.

7. **Manager team page → React** — see [TEAM_PAGE_REACT_PLAN.md](TEAM_PAGE_REACT_PLAN.md)
   Not started. The manager's hub (matches / transfers / squad tabs). Read-mostly. ~1 week.

8. **Tour (round) page → React** — see [TOUR_PAGE_REACT_PLAN.md](TOUR_PAGE_REACT_PLAN.md)
   Not started. The round hub; main win is SPA cohesion (seamless tour → match → lineup navigation).
   Do after match + lineup so nav targets are already React. ~1 week (less if RoundPlayers/Players
   React components are reused for the stat tabs).

9. **Auction → React** — see [AUCTION_REACT_PLAN.md](AUCTION_REACT_PLAN.md)
   Not started. Highest value (real-time bidding, heaviest jQuery — `_bid_block` ~650 lines) but
   highest risk (real-time + money/squad-critical) → do LAST. Polling first, WebSocket later.
   ~2–3 weeks; server-authoritative bid validation + a live parity dry-run are mandatory.

10. **"New" filter on the Players page**
    A boolean filter showing only `newbie?` players (auto-computed: joined current club within
    `Player::NEWBIE_PERIOD` = 3 months). The concept already exists end-to-end (`Player#newbie?`,
    serialized as `newbie`, rendered as the "NEW" badge) — only the filter wiring is missing. Mirror the
    existing `without_team` boolean filter: permit `:newbie` in `Api::PlayersController#filter_params` +
    a `filter_by_newbie` step in `Players::Query`; add `newbie` to the React `IFilter`
    (context/constants/helpers/URL-encode) + a checkbox in `PlayersFilters` and `PlayersFiltersDrawer`.
    No `package.json` bump (response shape unchanged). Gotcha: `newbie?` is Ruby-computed from
    `club_transfers` (no SQL column), so start with an in-memory `select(&:newbie?)` (Kaminari already
    paginates arrays; preload `club_transfers` before slicing to avoid N+1); move to a SQL scope only if
    the full-list perf becomes a problem. ~0.5–1 day.

11. **Monitoring: put something back in place** — see [MONITORING.md](MONITORING.md)
    Stage 1 shipped 2026-12-11 — do not rebuild it: `config/grafana/slow_requests.json` is live on
    the Grafana stack and `bin/loki` reads the same data from the shell, 14 days deep where logrotate
    keeps three. The §7 latency baseline is measured from it. What is still missing is everything that
    watches for *failure*, and it stays cheap — the next stage is 16 `curl` calls. The AppSignal gem
    was removed 2026-12-11; Rollbar still answers every report with `429 "This account has been
    deactivated"`, and there is no cron, front-end or uptime monitoring at all. Rollbar's gem stays
    for now because its six call sites are the only structured error reporting in the codebase and
    they sit on exactly the silent-failure paths below — `Scores::ScrapeAlert` is the alarm for the
    scrape failure that caused the standings freeze, and it is currently wired to a dead account. The audit found the gaps
    are not in error tracking — prod raises a handful of exceptions a day and 474 5xx in 14 days, 472
    of them one reboot — but in the two categories a server-side exception tracker structurally cannot
    see: silent job failures (the 20-day standings freeze, which exited 0 every run) and client-side
    failures (the blank-React-page incident, served as HTTP 200 throughout).
    Stage 2 shipped 2026-12-12: all 16 cron jobs ping Healthchecks.io after they run, carrying their
    exit status (`config/schedule.rb`). **Two follow-ups are owed on it.**
    *After 2026-12-20*, set each check's grace from its own ping history — the periods were
    calculated from the crontab, but the grace values are estimates, since nobody has measured how
    long any of these jobs takes. A week of pings makes that a measurement instead; the table and the
    reasoning are in `docs_local/HEALTHCHECKS_SETUP.md`.
    Both tasks were taught to fail on 2026-12-13: `standings:refresh` exits non-zero when it writes
    0 rows across every tournament (one zero is normal — a national tournament has no clubs to
    place), and `tours:live_inject` when the source answered for none of the matches in the live
    window. **One silent shape is still uncovered**: the source answers and we write nothing anyway,
    which is what `skip_round_check` being off does. `with_data` means "the page came back", not "a
    score changed", and separating those needs the injector to report its writes.
    Remaining after that, cheapest first: (1) Sentry Developer, front end first — it is the only
    option on the list that sees browser errors; (2) repoint the six `Rollbar.error`/`warning` call
    sites at it and drop that gem too. Total $0/mo. Note for sizing: at
    6.6M requests/month, full Sentry tracing does not fit the 5M-span quota on *any* plan, so tracing
    must go through `traces_sampler` — 100% on known-slow endpoints, 1–2% background.

12. **Page render: cache the chrome, stop rendering every page twice** — see
    [MONITORING.md](MONITORING.md) §7, `ToursController#show: diagnosed`
    Not started. `ToursController#show` is the biggest consumer of server time in the app — 1.06M
    requests and 66 hours per fortnight, 48% of it view rendering — and the measurement says the time
    is in two places, neither of them SQL. Every page builds the desktop layout *and* the mobile one
    (`show.html.haml` plus `_mob_show`), ships both and hides one in CSS: the second copy is 20% of
    render time on a mantra tour and 28% on a fanta one. And the navigation chrome (`_left_nav`,
    `_right_nav`, `_mob_header`) is 42 ms of the 87 ms a mantra round spends rendering — identical for
    every viewer of a league, and on *every* page, so the same cost sits inside `LeaguesController#show`,
    `LineupsController#show` and `MatchesController#show`, another 199,000 seconds per fortnight.
    There is no fragment caching anywhere in `app/views` and `config.cache_store` is commented out in
    both environments. Order: (1) cache the chrome, keyed by user+league — it pays on all four
    endpoints at once and survives both migrations below; (2) cache `standings/_table` and
    `_stats_section` on the league's `max(updated_at)`; (3) settle the cache store — the file store
    works on prod's 16G disk, Solid Cache gives a shared one with no new infrastructure; (4) remove the
    duplicate render; (5) fix `LeaguesHelper#user_team_by_league`, which never caches a `nil` and
    ignores its `league` argument (the nil costs 7 queries and no measurable time — do it for the
    argument bug, not for speed). Rough estimate for 1 and 4 together: half the view time, ~45 ms off a
    193 ms median, ~15 of the 66 hours. **Estimate, not a measurement.**
    Overlaps on purpose with item 2 (Viewport Migration retires the separate mobile DOM) and item 8
    (the React rewrite retires the HAML entirely) — but both are weeks away and the caching in steps
    1–3 is independent of either, so it is not work that gets thrown away.

## No detailed plan yet

- **ТаТоТаке leagues: their own slug and a place on the divisions page** — `tournaments.slug_suffix` is
  per *tournament*, so every league inside Ukraine (15) now mints `_ua`, including the ТаТоТаке ones
  that historically used `_uat` (115 teams carry it; those stay, but the series stops growing). Two
  halves to this: let a league override the tournament's suffix, and surface the ТаТоТаке leagues on
  the divisions page, where they are currently absent. Suffixes were filled in on production
  2026-11-24; the values live in `tournaments.slug_suffix`, nowhere in the repo. Note `nat` is
  deliberately shared by Euro, Nations League, World Cup and Africa Cup — the same squad is reused
  across them, and the `nat2`/`nat4` tails come from one manager playing a tournament in several
  leagues, not from a collision bug. `cl` is likewise shared by Champions League and Club World Cup.

- **Participation fees through Monobank acquiring** — today money never touches the app. The fees
  page (`app/views/welcome/fees.html.haml`) quotes 600 ₴ per Mantra league and 500 ₴ for the second
  tier, and that is the whole of it: there is no balance, no transaction and no `paid` flag anywhere
  in the schema. (The one `fee` column is `club_transfers.fee`, a Transfermarkt string like
  "€5.00m" — unrelated.) What records a paying manager is `joins.status`: `AuctionBidsController`
  moves the join `initial → pending` when he bids, and an admin then flips it to `approved` by hand
  in `Manage::JoinsController#approve`, after checking the transfer in his own banking app. So this
  is not "add a payment button" — it is giving the app the ledger it has never had. Three parts, in
  this order:
  1. **The ledger.** A row per movement (charge, payment, refund, discount, bonus) with the balance
     *derived* from them — never a mutable `users.balance` column, or the first webhook that fails
     halfway desynchronises the two with no way to tell which side is right. A join counts as paid
     when its charge is covered, so the money model hangs off `Join`, not off `User` alone (a user
     plays several leagues per season, and `Join` is already scoped per tournament per season).
  2. **Acquiring.** Monobank's merchant API (`api.monobank.ua/api/merchant/invoice/create`) plus its
     webhook. The traps are the ordinary ones and every one of them is ours to get right: verify the
     `X-Sign` header against the key from the pubkey endpoint, because an unverified webhook is an
     open "mark me paid" endpoint; make it idempotent, because Monobank retries and a double credit
     is real money; and poll invoice status as well, because a webhook that never arrives must not
     leave a paying manager unapproved. The token goes in credentials — see what the AppSignal key
     cost us by sitting in a tracked file.
  3. **Discounts.** The fees page already promises three, and they stack: −50 % for a newcomer who
     has not played a full season, −50 ₴ for each friend brought in who paid for at least one
     league, −50 ₴ for each additional league. None of it is modelled — there is no referral column
     on `users` at all — so the invite link, how a referral is attributed and in what order the
     three combine all have to be decided before a price can even be computed. Expect this part,
     not the acquiring, to take the longest.

  `Manage::JoinsController#approve` then becomes automatic once a join is covered, with the manual
  button kept for cash and for the cases that always turn up. Note the fees page is also the one
  that falls over on a missing tournament logo, so it is already load-bearing.

- **Player statuses** (injury / suspension / doubtful) shown when setting a lineup.
- **Break a tied auction bid by league position** — on the intermediate auctions (everything after
  the primary one), when the highest bid for a player is matched, give him to the team standing
  *lower* in the table at that moment, i.e. the worse-placed one. Today nobody gets him:
  `AuctionRounds::Manager#process_player_bids` only sells when `top_bids.one?`, so a tie falls
  through to `manage_bids` and every bid on that player is failed. The standing is already stored —
  `results.position`, written by `Results::Updater` from `Result#live_position`, with `Result.ordered`
  as the table's own ordering — so the tie-break is a lookup rather than a computation. Decided
  2026-10-06: if the positions are level as well — which they can be early in a season, before any
  tour has closed — the player still goes to nobody, and the primary auction keeps the current rule
  untouched. Needs specs around `AuctionRounds::Manager`. ~0.5 day.
- **xPoints after tour close** — expected points of a squad, computed after `tour.close!`.
- **Auto-bid in 2nd+ auction** from the wishlist. The wishlist shipped (`Wishlist` /
  `WishlistPlayer` / `Wishlists::PlayerUpdater`, 100 players per competition per season), and the
  slot picker on the auction round page already filters by it, so the shortlist a manager would bid
  from exists — what is missing is bidding from it unattended.
- **Reorder the user's teams** — in user settings, let the user drag-and-drop their list of teams to
  set a custom order; persist it and render the teams in that order in the left-nav menu.
- **Update npm packages** — react-select 5→6, rc-slider 10→11, chart.js 4→5, @floating-ui/react 0.26→1.x, etc.
- **Sandbox lineup builder** — a page where a manager composes a lineup on the pitch for himself, out
  of his own squad *and* every player of a chosen championship, purely to look at: no tour, no
  deadline, no scoring. Modelled on [FotMob's lineup builder](https://www.fotmob.com/uk/lineup-builder).
  Distinct from item 5, which rewrites the *real* lineup page — this one has no opponent, no malus
  rules to enforce and nothing to submit. Most of the parts exist: `TeamModule`/`Slot` already model
  the formations (ordered `slots`, `Slot#positions`, `Slot::POS_MAPPING`), the pitch markup and the
  slot picker live in `lineups/_lineup_form.html.haml` + `lineups/_slot_candidates.html.haml`,
  `SlotsController` already serves candidates for a slot, and `PlayerLineupSerializer` is the shape
  the picker already consumes. Scope the pool with `Player.by_tournament_round` /
  `by_national_tournament_round`. Build it as a React SPA page, not another jQuery one — item 5 is
  retiring that pattern. v1 keeps no records: hold the build in the URL (shareable) or
  `localStorage`. It must NEVER write to `lineups` — a sandbox row would be picked up by scoring,
  the standings and the autobot. Gotcha: a whole championship is thousands of players, so reuse the
  lazy-loaded picker and the paginated `Players::Query` rather than shipping the pool in one payload.
  ~3-5 days.
