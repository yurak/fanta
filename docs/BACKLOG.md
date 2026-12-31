# Feature Backlog

> Portable backlog kept in the repo so Claude Code can work with it on any machine after `git clone`.

## Prioritized (has a plan)

1. **Platform Upgrade** — see [RUBY_RAILS_UPGRADE_PLAN.md](RUBY_RAILS_UPGRADE_PLAN.md)
   Rails 8.1.4 and Ruby 3.4.13 are live on production (2026-11-24), Passenger is on 6.2.2
   (2026-11-28), and the Rails 8.1 framework defaults went live 2026-12-14 — `load_defaults` is on
   8.1 and the checklist initializer is gone, so the framework side of the upgrade is finished.
   What is left is Node 20.10 → 24 and Ubuntu 22.04 → 24.04, by replacing the instance rather than
   upgrading it in place: the box holds only ~129 M of real state, and its 16 G disk has 3.9 G free,
   which is no place to attempt a release upgrade. **22.04 standard support ends 2027-05-31** — five
   months from 2026-12-23 — after which ESM through Ubuntu Pro runs to 2032.

   Three things learned 2026-12-23 that change how this is scheduled. **Node 24 is verified** —
   `yarn install` and a full production webpack build both pass on v24.24.0, `yarn.lock` has no
   native modules at all, and `engines.node` must ship in the *same* commit as the server move or
   every deploy fails (see the plan). **The new instance must go in `eu-west-1a`, not the `1b` the
   current one sits in**: both RDS instances are in `1a`, so today every row read crosses an
   availability zone at $0.01/GB — $38/month and growing, ≈$460/year, eliminated for free by picking
   a different letter. And the migration therefore **pays for itself**, which makes January better
   than April: quiet cutover windows are Jan 6-8, Jan 10-12 and Jan 12-15.

2. **Viewport Migration** (mobile-first)
   8 stages, not started. Scope: legacy haml on the `application` layout (React pages are already device-width).

3. **Sign-in + Flutter app v1** — see [MOBILE_APP_PLAN.md](MOBILE_APP_PLAN.md)
   The app is largely built and lives in its own private repository,
   `BohdanChaban/mantra-flutter-app`: every read-only screen the plan asks for except the login,
   with the Dart client generated from the OpenAPI spec and no imagery at all (clubs are drawn as
   tiles from their colours and initials, which settles the plan's Part C).

   Two decisions have since narrowed what is left. The anonymous `/api` **stays open** for now
   (2026-12-28) — gating an endpoint would ground the screen built on it, and the web has no
   ownership check either, so the wall it removes is registration, not privacy. And sign-in uses
   **a bearer token of our own** (2026-12-31), on the pattern already shipped for MCP: a random
   token kept as a SHA-256 digest, an `api_tokens` row per device, and an
   `Api::SessionsController` on `ActionController::API` so that no session, cookie, CSRF filter or
   Warden failure app is anywhere near it. Neither `devise-jwt` nor the Devise session is used, and
   no Devise setting changes — which is what makes "no effect on the web" visible in the diff.
   Login is not for reading, which stays public; it is for `dashboard`, `team_order`, the wishlist
   and auction drops, and later for setting a lineup through the services the MCP work already
   proved. Brings one new exposure — an open sign-in endpoint needs throttling — which Rails
   8.1's own `rate_limit` covers without a gem, keyed on `request.remote_addr` rather than
   `remote_ip`, since nothing sets or strips `X-Forwarded-For` in front of this app.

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

    **Do this one first, and it is not caching.** Found 2026-12-23 with `pg_stat_statements`:
    `ApplicationController#preload_nav_teams` runs on **every HTML request of every signed-in user**
    and preloads `:results` and `:teams` for each of that user's leagues. Those two statements are
    **44% of every row the database returns** — `SELECT results.* WHERE league_id IN (…)` alone is
    25.8%, 20.7 M calls at 307 rows, and at **1313 bytes per row across 18 columns** that is
    **≈40 GB/day**, about a third of the entire cross-AZ transfer bill (`docs_local/AWS_COSTS.md`).
    The whole `results` table is 7,821 rows and 10 MB; we re-read it roughly 800,000 times.

    What it buys is a boolean. `LeaguesHelper#league_link` asks `league.results.any?` to decide
    whether to link at the results page, and `user_team_by_league` wants one team out of `:teams`.
    Replace both with a single grouped query per request — `Result.where(league_id: ids).distinct
    .pluck(:league_id)` returns ~20 integers instead of 307 wide rows — or a counter cache. Dropping
    `:results` from the preload without that would restore an N+1, so do them together.

    **This also bounds what the caching below can buy.** Fragment caching skips *rendering*; it does
    not skip a preload that has already run in the controller. Step 2 (`standings/_table`) is
    rendering exactly this data, so caching it leaves all 40 GB/day on the wire. Fix the payload
    first, then cache what is left.

    **Six hazards, all verified on production 2026-12-22 before any of this is written.**

    *(a) Caching is already live, and it outlives deploys.* `config.cache_store` is commented out in
    `production.rb`, but Rails' default applies and `perform_caching` is true, so `Rails.cache` is
    **already** an `ActiveSupport::Cache::FileStore` on `tmp/cache` — and `tmp/cache` is in
    `linked_dirs`, so it is `shared/tmp/cache` and **survives every release**. The first `cache do`
    block anybody writes starts persisting across deploys with no config change and no review.

    *(b) The template digest does not cover helpers.* Rails invalidates a fragment when its
    **template** changes, not when a helper or model method the template calls changes. The chrome is
    built almost entirely out of helpers — `league_link`, `user_team_by_league`, `any_wishlist?`,
    `logo_path`, `avatar_path` — so editing one ships a new release that keeps serving the old
    markup. It fails in production only: development runs `null_store`.

    *(c) `_right_nav` carries live state, and nothing touches the league.* It renders the LIVE badge,
    the next match, the active tour's locked status and the auction badge, all of which change on the
    2-minute and 15-minute crons rather than on a user action. `Tour`, `Team` and `Auction` all
    `belongs_to :league` **without `touch: true`**, so `league.updated_at` does not move when a tour
    locks or an auction round advances — it is the wrong cache key. Either the key carries tour status
    and auction state, or the nav is split into a cached shell and an uncached live strip.

    *(d) `_left_nav` varies by more than user + league.* Every string goes through `t()`, so a key
    without `I18n.locale` serves Ukrainian chrome to an English reader. `current_user&.admin?` adds
    the manage and rails_admin links to the help modal, so a key without it either leaks those to a
    normal user or hides them from an admin. Add `any_wishlist?` and the current league (it drives
    `nav-logo-#{team.league == league}`) and the real key is user × league × locale × admin — many
    entries for a fragment this cheap, so measure the hit rate before assuming it pays.

    *(e) Disk.* The box is at 75% of 16 G with 3.9 G free, and `FileStore` has neither a size cap nor
    eviction: it grows until something clears it. The only thing that does is the weekly
    `tmp:cache:clear` (Sunday 04:20), which also cold-starts everything at once. Item 1 says this disk
    has no room for an OS upgrade — filling it with cache files makes that job harder.

    *(f) Dropping the duplicate render is a behaviour change, not a perf change.* `tours/show.html.haml:69`
    renders `_mob_show` unconditionally, and CSS hides whichever is wrong — which is **always correct,
    on any device**. Choosing server-side means device detection, and a wrong guess serves the wrong
    layout with no fallback, on every page for every user, to buy 20-28% of render time. The safe
    version is responsive markup serving both, which is a view rewrite rather than a conditional.

    **Verify with allocations, not with p95 alone.** Per-request allocations are what prove the work
    changed; the daily p95 can be read any way you like. Both failure modes are already on record in
    MONITORING.md §7 — the query fixes looked like wins and bought ~2 ms, and the team page looked
    like a regression while its allocations sat flat at 317-329k and only its traffic moved.

## No detailed plan yet

- **Take the queries out of `DivisionLevelSerializer`** — it is the ONLY serializer in the repo that
  queries, and the query sits where it cannot be batched: `Api::DivisionsController#index` builds one
  serializer per division level, so each runs its own `SELECT … FROM leagues` plus its own preloads.
  Measured 2026-12-27 on tournament 2, six levels: **61 queries, six of them the same leagues load**.
  The project already does this correctly elsewhere — `Divisions::ExchangeCalculator` loads every
  league of a (tournament, season) once and `group_by(&:division_level)`. Split it the same way: the
  filter fragment becomes a `League.by_division_level` scope, beside the `by_season` / `by_tournament`
  it already has; the assembly (which leagues, grouped by level, with `ordered_results: :team`
  preloaded) moves to `app/services/divisions/`; the controller hands each serializer its own slice
  through `instance_options`, leaving the serializer pure like the other twenty. Not urgent — the
  N+1 predates the 2026-12-27 `league_link` fix and that fix is green on its own.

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

13. **Two small payload leaks left after the nav preload fix** — see [MONITORING.md](MONITORING.md) §9
    Both measured 2026-12-24, both an order of magnitude below what was just removed, so neither is
    urgent — recorded so they are not rediscovered from scratch.

    *`Api::LeaguesController#filtered_leagues` preloads `:results` for every viewable league.* That
    is **800 leagues and 7,821 rows — the entire `results` table — at 1313 bytes a row, 9.8 MB per
    call.** It exists to answer `league.results.any?` inside `league_link`, the same boolean the nav
    preload was feeding. Removing the preload outright would restore an N+1 across hundreds of
    leagues, so this one needs a grouped `Result.where(league_id: ids).distinct.pluck(:league_id)`
    or a counter, not a deletion. **The endpoint is called 34 times a day** out of 201,197 requests,
    so the whole thing is ~333 MB/day — under 1% of what the nav preload cost.

    *`Club.for_tm_id` loads 350 of 448 clubs and filters in Ruby.* The fallback branch,
    `where.not(reserve_club_ids: ['--- []', nil]).find { ... }`, runs when the `tm_url` match misses:
    13 k calls/day at ~96 KB, **≈1.25 GB/day**. No index helps — `reserve_club_ids` is YAML text in
    a string column. It is an import path (`PlayerHtmlParser`, `ApiParser`,
    `ClubTransfers::HistoryImporter`, `RequestBuilder`), not a web request, and
    `HistoryImporter` already keeps a `@club_cache`; the fix is to build the reserve-id map once per
    run rather than per call.

    **For scale**: removing `:results` and `:teams` from `ApplicationController#preload_nav_teams`
    on 2026-12-24 took **≈50 GB/day** off the wire. These two together are about 1.5 GB/day, and
    half of that is an importer.

14. **Load one active tour per league instead of every tour of every league** — see
    [MONITORING.md](MONITORING.md) §9
    Measured 2026-12-24, after `:results` and `:teams` came out of
    `ApplicationController#preload_nav_teams`. What is left in that preload is
    `{ tours: :tournament_round }`, and it is now the largest single payload on the wire:
    **`tours` ≈6.3 GB/day and `tournament_rounds` ≈6.2 GB/day**, together ~12.5 GB.

    It loads **840 tour rows** for a 26-league user — every tour of every league, a whole season
    each — to pick **one tour per league**. `League#active_tour` then sorts them in memory through
    `earliest_loaded_tour`.

    **Do not simply delete it, the way `:results` and `:teams` were deleted.** Measured on the same
    user:

    | | queries | tour rows held |
    |---|---|---|
    | with the preload | 7, and `active_tour` is free | 840 |
    | without it | 5, then **+26** for `active_tour` | 0 |

    Both paths pick the same tours (verified), but removal costs ~24 extra queries on every page of
    every signed-in user — roughly 4.8 M a day — and they are not cheap `EXISTS` lookups:
    `earliest_queried_tour` eager-loads `tournament_rounds` and sorts on status priority and
    deadline. Trading ~16 GB/day for that is not obviously right.

    **The fix is a single query that returns only the active tour per league**, which keeps the
    query count where it is and drops 840 rows to 26:

    ```sql
    SELECT DISTINCT ON (tours.league_id) tours.*
    FROM tours JOIN tournament_rounds ON tournament_rounds.id = tours.tournament_round_id
    WHERE tours.league_id IN (...)
    ORDER BY tours.league_id, <the ACTIVE_TOUR_PRIORITY ranking>, <deadline, direction by closed>
    ```

    The ordering already exists in `League#earliest_queried_tour`; generalise it to many leagues.

    **Budget a day, most of it verification.** Getting this wrong is silent — the nav keeps working
    and simply links to a different tour. `loaded_deadline_key` returns `Float::INFINITY` for any
    tour whose `tournament_round` is not loaded, so a half-done preload changes the answer without
    raising anything. When the current preload was added, 499 league/tour pairs across 25 managers
    were compared on both paths before shipping; the replacement needs the same check.

15. **Security: two code holes left, and the dependency backlog the scanners uncovered**
    Audited 2026-12-25, scanners wired up 2026-12-26.

    **Done:** `brakeman` and `bundler-audit` are in the Gemfile (`:development, :test`), gated in
    CI after RuboCop, and runnable locally as `bundle exec rake security`. Brakeman's default check
    set reports **0 warnings**; its optional checks (`-A`) add 40 — 35 `Unscoped Find`, 4 reverse
    tabnabbing, and `config.force_ssl` being commented out in `production.rb` (nginx redirects, so
    the cookie `secure` flag is what is actually missing). Those are a separate pass, not a gate.

    *The audit's own correction:* the first bundler-audit run was reported here as finding two
    advisories. It had run against a stale `ruby-advisory-db`. With `--update` the real figure was
    **105**, across 25 gems. Updating everything that fits the Gemfile's existing constraints —
    `rails` 8.1.4 → 8.1.4.1, plus `rack`, `nokogiri`, `loofah`, `addressable`, `rails-html-sanitizer`,
    `net-ssh`, `rubyzip`, `rdoc`, `bootsnap`, `json`, `crass`, `rack-proxy`, `rails_admin` 3.3.0 →
    3.3.2, `selenium-webdriver`, `websocket-driver` 0.8.2 → 0.9.2, `websocket-extensions` 0.1.5 →
    0.3.0 — plus lifting the `puma` pin from `~> 6.0` to `~> 7.2` (nothing in production runs puma;
    Passenger serves the app) took it to **4**. Those four are parked in `.bundler-audit.yml`, each
    with its reason and its way out; that file is the list to revisit, not this paragraph:

    | gem | have | needs | blocked by |
    |---|---|---|---|
    | `devise` | 4.9 | 5.0.4 | major upgrade; neither advisory touches us (no `:confirmable`, no `:timeoutable`) |
    | `shakapacker` | 7.1 | 9.5.0 | `react_on_rails` 13.4 does not support 8/9 — the two move together |
    | `simplecov` | 0.22 | 1.3.3 | `coveralls_reborn` pins `~> 0.22.0`; test-only |

    **Still open — CSRF is switched off on `UsersController#update`.** `skip_before_action
    :verify_authenticity_token, only: :update`, so any cross-site form can post to it on behalf of
    a logged-in visitor. `user_params` permits `avatar, ital_pos_naming, locale, name,
    notifications, time_zone` — no email, no password, so this is not account takeover. It is
    enough to rename someone silently or **switch their notifications off**, which in a fantasy
    league means a missed deadline and an unset lineup. The skip is almost certainly there because
    the React page posts without the token; the fix is to send the token from the client, not to
    drop the check. Brakeman does not flag this — it has no check for a skipped token on a
    non-GET action, which is exactly why it is written down here.

    **Still open — `article.description.html_safe`** in `articles/show.html.haml:48`. Writing an
    article is gated by CanCanCan and only `admin?` gets `can :manage, :all`, so this is an
    admin-to-user stored XSS, not a public one. Low urgency while the only authors are admins — and
    a hole that opens silently the day a description starts arriving from anywhere else.

    **Dependency triage on the JS side, so the next person does not re-do it.** `yarn audit`
    reports 8 critical and 183 high. **All eight criticals sit under `webpack-dev-server`**
    (`proxy-addr`, `websocket-driver`, `shell-quote`, `path-to-regexp` via express/sockjs/launch-editor),
    which never runs in production — nginx serves compiled assets, and no Node process serves
    requests. Exploiting them needs repo or CI access already. The same goes for `js-yaml`
    (shakapacker, cosmiconfig), `serialize-javascript` (a webpack plugin) and `cross-spawn`
    (eslint, webpack-cli). This is why `yarn audit` is NOT a CI gate: it would be red forever on
    findings that cannot reach a user.

    Three packages actually reach browsers:

    | package | have | fixed in | note |
    |---|---|---|---|
    | `follow-redirects` (via `axios`) | 1.16.0 | 1.16.1 | a patch bump, a `resolutions` line |
    | `@remix-run/router` (via `react-router-dom`) | 1.14.2 | 1.23.2 | XSS via open redirect, within 1.x |
    | `react-router` | 6.21.2 | **7.18.3** | ReDoS in `matchPath`; no 6.x fix, so a major upgrade |

    `package.json` already carries `resolutions`, so the first two are a line each.

    Checked and found clean: no SQL injection (the three interpolations in `Managers::Leaderboard`
    and `Players::Query` splice constants and bind the user's value with `?` after `.to_i`), and the
    `raw()` calls in the Kaminari templates render the repo's own locale strings.

16. **Rotate the SSH key, and stop hard-coding it while you are there**
    `mantrakey` is RSA, issued 2020, and has been the only way into both boxes for six years — long
    enough that nobody can say which machines still hold a copy. Not urgent, and deliberately NOT
    done during the 2026-12-29 instance cutover: the new box takes the same key so that the deploy
    and both database scripts keep working untouched.

    The reason it is a task rather than a one-liner is that the path is written down in three
    places, two of them committed code:

    ```
    bin/db_pull:7               SSH_KEY="$HOME/.ssh/mantrakey.pem"
    bin/db_push_to_staging:19   SSH_KEY="$HOME/.ssh/mantrakey.pem"
    config/application.yml:16   DEPLOY_SSH_KEY: "~/.ssh/mantrakey.pem"
    ```

    So do the rotation and the cleanup together, in this order: generate an **ed25519** key; append
    it to `authorized_keys` on the box ALONGSIDE the old one; make both `bin/*` scripts read
    `DEPLOY_SSH_KEY` with the current path as the fallback, so a future rotation is one line in
    `application.yml` and no code change; point `DEPLOY_SSH_KEY` at the new key; prove a deploy and
    a `bin/db_pull` both work on it; only then remove the old key from `authorized_keys` and delete
    the AWS key pair. Keeping both keys live until the new one is proven is what makes this
    reversible — pulling the old one first turns a typo into a locked-out server with no console.

    `mantrakey2023` also exists in the account and is used by nothing we could find; confirm and
    delete it in the same pass.

17. **Stop Alloy on the old box once the cutover has held**
    Both boxes ship to Loki under the SAME stream labels — `app=fanta`, `env=production`,
    `service_name=fanta`, `stream=nginx|rails` — and differ only by `host`
    (`ip-172-31-39-196` old, `ip-172-31-19-133` new). That is what makes the new box visible on
    every existing dashboard without a single panel edit, and it is also the trap: nothing in the
    panels separates the two. Any query that does not group `by (host)` adds them together, so for
    as long as both run, a rate panel reads as doubled traffic and an error count as doubled errors.

    It is deliberately NOT part of the cutover itself. The old box stays up and stopped-not-
    terminated for a week as the rollback (plan, Phase 8 step 8), and a rollback with no logs is
    not a rollback. So leave Alloy running while the old instance is still a candidate to serve
    traffic, and do this when the instance is stopped for good:

    ```
    sudo systemctl disable --now alloy
    ```

    `disable` as well as `stop`, or starting the instance again to investigate something silently
    puts the double-counting back. Then confirm `ip-172-31-39-196` has aged out of the `host` label
    values and re-read any dashboard panel whose numbers looked high during the overlap — those
    readings were wrong, not a traffic spike.

    Until then, read dashboards with `host="ip-172-31-19-133"` pinned, rather than trusting a
    total.
