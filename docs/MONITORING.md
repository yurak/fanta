# Monitoring: where we stand and what to do about it

Research done 2026-12-10. Prices and quotas were read that day; re-check before acting on them.

This is the record of an audit of what the project actually observes about itself in production,
what it does not, and what the options cost. Read [LOG_SHIPPING.md](LOG_SHIPPING.md) alongside it —
that one is the how-to for the part that already works.

## 1. What is actually running

| Layer | Tool | State |
|---|---|---|
| Log shipping | Grafana Alloy → Grafana Cloud Loki | **working** — `alloy` active + enabled on prod |
| Request logs | lograge (logfmt, one line per request) | **working** — includes `duration`, `view`, `db`, `user_id` |
| Error tracking | Rollbar 3.5.2 | **dead** — account deactivated, every report rejected |
| APM / performance | AppSignal 3.12.6 | **off** — `active: false` in all environments |
| Cron / scheduled jobs | — | **nothing** |
| Front-end errors | — | **nothing** |
| Uptime checks | — | **nothing** |

### Rollbar is not merely unconfigured, it is rejected

The gem is wired correctly: token present in credentials, `enabled = true`, `code_version` bound to
`Fanta::Release.revision`. Production answers:

```
[Rollbar] Got unexpected status code from Rollbar api: 429
[Rollbar] Response: { "message": "This account has been deactivated.
                      To reactivate it, log in to Rollbar and choose a plan." }
```

So since the account lapsed, **every** error report has been dropped on arrival. Note this also
retires the claim in the AppSignal backlog entry that "Rollbar covers the errors" — nothing does.

### AppSignal: removed 2026-12-11

The push key was rejected, the dashboard unreachable, and the key had leaked into git history before
2026-11-24 so it could not be rotated without the account. The agent had been `active: false` in
every environment since 2026-11-25, and the audit found **no `Appsignal.*` call anywhere** in `app/`,
`lib/`, `config/initializers/` or `spec/` — it was a gem in the boot path and nothing else. It is
gone: `Gemfile`, the `appsignal/capistrano` line in `Capfile`, and `config/appsignal.yml`. The
`appsignal.push_api_key` entry in credentials goes with it. Removing it changed no behaviour, which
is what made it safe; see the pricing note in §4 for why it was a poor fit regardless.

Rollbar was deliberately **not** removed in the same pass. Its six `Rollbar.error`/`warning` call
sites are the only structured error reporting in the codebase, and they sit on the silent-failure
paths of §2 — deleting the gem would delete the instrumentation, not just the vendor. They become
`Sentry.capture_exception` in one pass once §6 stage 2 lands. The dead account costs 4–5 rejected
reports a day, against AppSignal's 1,484 in half a day.

## 2. What the gaps have already cost

Three incidents in the repo's own history, each of a kind that an error tracker alone cannot catch:

- **League tables froze for 20 days** (2026-11-08 → 11-28). `Standings::FotmobParser` hit a 308 that
  RestClient does not follow; both the fetch and the parse are rescued into `Rails.logger.warn`, so
  `standings:refresh` exited 0 and reported "0 rows" every run. No exception was ever raised.
- **Live scores wrote nothing while reporting success.** With `skip_round_check` off, the round
  number never matches, `match_writable?` is false, and `Tours::LiveInjector` still logs
  `with_data: 1, failures: 0`.
- **Every React page went blank** on a stale `runtime.js` (`__webpack_require__.h is not a
  function`) while the Rails layout around it rendered and nginx returned 200 throughout.

The first two are silent *job* failures; the third is a *client-side* failure. Neither category is
visible to a server-side exception tracker, which is why "we had Rollbar" would not have helped even
when the account was alive.

## 3. Error volume, measured

Taken from nginx access logs on prod, 14 days to 2026-12-10:

- **~220,000 requests/day** (~6.6M/month)
- **474 responses with a 5xx status in 14 days** — of which 472 fell on 2026-11-30, the box reboot
- Rails `production.log` for 2026-12-10: the only exception class present is
  `ActionController::RoutingError` (62), already filtered to `ignore` in `config/initializers/rollbar.rb`
- Rollbar reports attempted that day: **2**, both `status=406` on `GET /` from a bot sending
  `Accept: text/plain`

The application is, by this measure, quiet. **Error quota is not what any plan choice turns on** —
front-end error volume is the unknown, because it has never been measured at all.

## 4. Options and what they cost

### Grafana Cloud — already ours

Free tier: 10k active metric series, 50 GB logs/month, 50 GB traces/month, 14-day retention.
We are already on it for logs and well under the limit.

This matters more than it first appears. lograge emits logfmt, Loki parses logfmt natively, and
`duration` is already a field in every line. **Slow-request visibility therefore needs no new
vendor and no code change — only a dashboard**, e.g.

```logql
quantile_over_time(0.95,
  {app="fanta", stream="rails"} | logfmt | duration != "" | unwrap duration [5m]
) by (controller, action)
```

(Labels as `config/alloy/fanta.alloy` sets them; LOG_SHIPPING.md §"Alerts worth having" has more
queries against the same stream.) §5 takes this further: the same lines also carry `db` and `view`,
which split a request into layers without instrumenting anything.

The free tier also carries traces (Tempo), reachable from Rails through OpenTelemetry, and Grafana
Alerting, which LOG_SHIPPING.md already sketches alert rules for.

### Sentry

| Plan | Monthly | Annual | Seats |
|---|---|---|---|
| Developer | free | — | **1** |
| Team | $29 | $26/mo | unlimited |
| Business | $89 | $80/mo | unlimited |

Quotas are identical across all three except errors (5k on Developer, 50k on Team and Business):
5M spans, 50 session replays, 5 GB logs, 1 GB attachments, **1 cron monitor, 1 uptime monitor**.
Retention 30 days on Developer, up to 90 on Team/Business. Overage is pay-as-you-go: errors
$0.000363 each, cron monitors $0.78/mo, uptime $1.00/mo, logs $0.50/GB.

**The span quota is the thing to understand.** At 6.6M requests/month and one transaction per
request, each transaction producing a dozen-plus spans, full tracing does not fit in 5M spans on
*any* plan — Business included. Tracing therefore has to be sampled, via `traces_sampler`: 100% on
the handful of endpoints known to be slow, 1–2% as background. Done that way the cost is flat and
the quota is irrelevant, which is the actual argument for Sentry here.

What Sentry gives that Grafana does not: error grouping and deduplication, release/suspect-commit
attribution (our `Fanta::Release` already feeds exactly these fields to Rollbar), and a browser SDK
with source-map support — the only option on this list that sees front-end failures.

### AppSignal

Priced by **monthly request volume**, from roughly $23/mo billed annually for 250k requests. We do
6.6M. Paying by raw request count for traffic that is 99% uninteresting is the wrong shape for us,
independently of the account problem.

### Healthchecks.io

Free (Hobbyist): **20 checks**, 3 team members, 100 log entries per check. Business $20/mo for 100
checks. Open source and self-hostable.

16 cron entries fit the free tier with room to spare, at $0 against $11.70/mo for the same count of
Sentry cron monitors. A dedicated tool, and better at the job.

## 5. Finding a bottleneck: three levels

"Which endpoint is slow" and "why" are different questions, and they are answered by three
different things. They stack: each level is more work to set up and only worth reaching for when the
one below it has stopped being enough.

### Level 1 — which layer: db, view or Ruby. Available now, no setup

lograge already writes the breakdown on every line, not just the total:

```
duration=74.80 view=2.67 db=23.74 allocations=52052
```

Three of those are a layer split: `db`, `view`, and the remainder `duration - db - view`, which is
Ruby itself — controller, serializers, anything done in memory. In Grafana that is one stacked panel
built from three queries:

```logql
quantile_over_time(0.95, {app="fanta", stream="rails"} | logfmt | unwrap db [5m]) by (controller, action)
quantile_over_time(0.95, {app="fanta", stream="rails"} | logfmt | unwrap view [5m]) by (controller, action)
quantile_over_time(0.95, {app="fanta", stream="rails"} | logfmt | unwrap duration [5m]) by (controller, action)
```

Take p95, not the mean: the mean hides exactly the requests worth looking at — `SlotsController#index`
sat at a 120 ms median while its p95 was 2.6 s.

**This is built: [`config/grafana/slow_requests.json`](../config/grafana/slow_requests.json).** Import
it with Dashboards → New → Import → Upload JSON, and pick the data source whose name ends in `-logs`
(the picker defaults to Prometheus, which is the usual reason the screen comes up empty). Five panels:
p95 by endpoint, a table of the range sorted by total time burned, the db/view/ruby split, the
p50/p95/max spread, and allocations. `$controller` and `$action` are regex text boxes, `.*` by default
— narrow them to read one endpoint.

The layer split uses *averages* rather than quantiles on purpose: an average is linear, so
`avg(duration) - avg(db) - avg(view)` is exactly `avg(duration - db - view)`. Subtracting one
percentile from another would not mean anything, since they describe different requests.

This level points straight at the `SlotsController#index` N+1 of §7, but read it correctly: over three
days the endpoint averages 293 ms of which **db is 30% and Ruby 68%**, at a p95 of 469,587 allocations
per request. It is *not* database-bound. That matches the benchmark — 3,000 query events of which only
1,314 reached Postgres — because what an N+1 of this shape costs is ActiveRecord overhead and object
churn, not time waiting on the database. lograge's `db` is ActiveRecord's own runtime for executing
statements; building a thousand relations and instantiating their results lands in the remainder.

> An earlier draft of this file read `avg db = 96 ms` against a `p50` of 120 ms and concluded the time
> was mostly database. That compared a mean against a median — different statistics of different
> requests — and the conclusion was wrong. Compare means with means: `db` against `duration`, both
> averaged.

`allocations` is the companion signal and is free: a request that is Ruby-heavy *and* allocating
hundreds of thousands of objects is churning, which is a different fix from a slow query.

Level 1 cannot tell you *which* query, only that it was queries.

### Reading Loki from the command line

A dashboard answers a question you already know how to ask. For everything else there is
[`bin/loki`](../bin/loki), which runs LogQL through the Grafana datasource proxy and prints a table:

```
bin/loki endpoints --from 14d        # where server time goes, by controller#action
bin/loki days                        # requests per calendar day
bin/loki query 'sum(count_over_time({app="fanta", stream="rails"} [1h]))'
bin/loki tail '{app="fanta", stream="nginx"} |= " 500 "' --limit 20
```

This is the only way to look further back than three days: `logrotate` keeps `production.log` plus two
older files on the box, while Loki holds 14 days of both the `rails` and the `nginx` stream.

**The token.** Reading needs a Grafana *service account* token, which is not the token Alloy ships
with — that one comes from the Cloud Portal's access policies, carries `logs:write` only, and answers
`401 invalid scope` on any read.

1. `https://<stack>.grafana.net/org/serviceaccounts` → **Add service account**
2. Name it, role **Editor** (Viewer is enough to read; Editor also allows writing dashboards) → **Create**
3. **Add service account token** → **Generate token**. It is shown once.
4. Store it outside the repo:
   ```bash
   mkdir -p ~/.config/grafana && chmod 700 ~/.config/grafana
   printf '%s' '<token>' > ~/.config/grafana/sa_token && chmod 600 ~/.config/grafana/sa_token
   ```
5. Check it without printing it:
   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' \
     -H "Authorization: Bearer $(cat ~/.config/grafana/sa_token)" \
     https://<stack>.grafana.net/api/datasources
   ```

The same token covers `/api/dashboards/db`, so a dashboard change can be pushed from the repo instead
of re-imported by hand.

**Two traps worth knowing before writing LogQL by hand.** `| logfmt` turns every field of a lograge
line into a label, so an `unwrap` range aggregation without its own `by (...)` groups by `path`,
`user_id`, `allocations` and the rest at once, and Loki refuses it at `maximum number of series (500)
reached`. Wrap it in `avg()`/`sum()` or give it a `by` — this is what left the dashboard's Spread panel
blank on first import. And Grafana gives one `/api/ds/query` call a single ~2 minute budget however
many targets it carries, so nine 14-day aggregations in one request fail with a bare
`plugin.requestFailureError`; `bin/loki` therefore sends each query separately, three at a time.

### Level 2 — which query: the trace waterfall

Grafana's Trace View (Tempo) renders a request as a nested waterfall: the controller action, the view
render, and every ActiveRecord query as a child span with its own duration. An N+1 needs no analysis
there — it is a thousand identical narrow bars in a row.

For Rails: `opentelemetry-instrumentation-all` (or just `-rails` and `-active_record`), configured in
an initializer, exporting over OTLP. Grafana Cloud Free includes 50 GB of traces/month at 14-day
retention.

Two cautions. `db_statement: :include` puts SQL text into span attributes — check what ends up in
`WHERE` clauses before enabling it. And sampling is as necessary here as it is for Sentry (§4): 6.6M
requests/month is not worth shipping whole, by volume or by cost.

### Level 3 — which method: flame graphs

When the time is Ruby's rather than the database's — `TeamsController#show` spends only 186 ms of its
580 ms median in `db` — tracing stops helping, because it sees library boundaries and not our own
call stack. That is what Grafana Pyroscope and the flame graph panel are for; its Ruby SDK tags
profiles by controller and action automatically.

Caveat: linking traces to profiles is **CPU-only** for Ruby, and spans shorter than the sampling
interval are not captured at all.

> Verified for this project: level 1 only — the fields were read off production and the §7 tables are
> computed from them. Levels 2 and 3 are from vendor documentation; the Tempo export configuration was
> not tried, and the Pyroscope docs disagree between versions about which profile types Ruby supports.

## 6. Recommendation

| Need | Tool | Cost |
|---|---|---|
| Slow requests | Grafana dashboard over logs we already ship | $0, no code |
| Cron / scheduled jobs | Healthchecks.io free | $0 |
| Errors + front-end | Sentry Developer | $0 |
| **Total** | | **$0/mo** |

Order of work, cheapest-first and each independently useful:

1. ~~**A Grafana dashboard for request latency.**~~ Done 2026-12-11:
   `config/grafana/slow_requests.json` is live and `bin/loki` queries the same data from the shell.
   It is how both §7 diagnoses were found.
2. **Cron check-ins.** The 20-day standings freeze is the most expensive incident in the project's
   history and no error tracker would have caught it. 16 `curl` calls appended to the crontab.
3. **Sentry on the front end first**, back end second. The front end has never had any error
   tracking; the back end currently raises a handful of exceptions a day.
4. **Remove the two dead gems** — Rollbar and AppSignal — once something replaces them.

If team access or 90-day retention is wanted later, Sentry Team is $26/mo billed annually; keep
crons on Healthchecks regardless, as it is free and better.

Deliberately **not** recommended: self-hosted Sentry. It wants ~16 GB RAM and 4 cores; staging has
3.8 GB and prod is no larger, so it would need a new instance costing more than Team.

## 7. Baseline: the slowest endpoints today

Measured with [`bin/loki`](../bin/loki) over the 14 days to 2026-12-10 22:29 UTC — **2.93M requests**,
the full retention Grafana Cloud holds. Durations in ms, `alloc` is p95 object allocations per request.
Kept here so a later change can be compared against it.

| Endpoint | requests | total s | p50 | p95 | max | db | view | ruby | alloc |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `ToursController#show` | 1,055,132 | **238,641** | 193 | 403 | 3,595 | 32% | 48% | 19% | 111,874 |
| `LeaguesController#show` | 876,934 | 105,426 | 112 | 169 | 1,892 | 33% | 48% | 19% | 32,559 |
| `LineupsController#show` | 204,583 | 55,005 | 240 | 443 | 3,436 | 30% | 50% | 20% | 72,727 |
| `MatchesController#show` | 115,932 | 38,831 | 337 | 668 | 3,318 | 26% | 49% | 25% | 197,903 |
| `SlotsController#index` | 111,994 | 18,132 | 110 | 339 | 6,941 | 29% | 4% | **68%** | 97,786 |
| `TeamsController#show` | 16,458 | 12,302 | 614 | 1,832 | 6,682 | 25% | **67%** | 7% | 322,902 |
| `WelcomeController#index` | 18,402 | 8,897 | 455 | 1,030 | 4,848 | 17% | **82%** | 1% | **564,572** |
| `ToursController#tournament_players` | 55,097 | 7,511 | 132 | 225 | 1,805 | 24% | 3% | **73%** | 90,992 |
| `Api::LeaguesController#show` | 137,449 | 5,188 | 29 | 73 | 1,249 | 34% | 32% | 34% | 6,491 |
| `PlayersController#show` | 105,396 | 4,914 | 40 | 110 | 955 | 35% | 17% | 49% | 25,824 |
| `ToursController#league_players` | 49,121 | 4,646 | 87 | 154 | 1,047 | 29% | 5% | **66%** | 49,335 |
| `Api::TournamentsController#index` | 6,999 | 4,401 | 584 | 975 | 2,940 | 16% | 2% | **82%** | **606,904** |
| `Api::PlayersController#index` | 7,175 | 3,671 | 423 | 1,120 | 5,525 | 23% | 54% | 23% | 422,648 |
| `Api::LeaguesController#index` | 4,994 | 2,818 | 519 | 910 | 2,970 | 7% | 32% | **61%** | 231,028 |
| `ToursController#inject_scores` | 137 | 1,639 | **10,917** | 26,482 | **35,734** | 19% | 0% | 81% | **7,245,713** |
| `ClubsController#show` | 1,086 | 986 | **1,068** | 1,537 | 2,364 | 20% | **78%** | 3% | 538,432 |
| `Api::PlayersController#stats` | 13,697 | 1,415 | 94 | 172 | 1,123 | **53%** | 29% | 18% | 18,063 |

The top 25 endpoints burn **145 hours** of server time in 14 days, about 10.3 h/day. `ToursController#show`
alone is **66 hours** of that — 46% — not because it is slow but because there are a million of them.
Half of it is template rendering: **32 hours of HAML in a fortnight for one action**. Nothing else in the
system is in that league, and no query optimisation touches it; fragment caching does.

Read the layer split before picking a target. Three separate shapes show up:

- **View-bound** — `WelcomeController#index` (82%), `ClubsController#show` (78%), `TeamsController#show`
  (67%), and the four big `#show` actions at ~48%. Caching and partial-count work, not SQL.
- **Ruby-bound and allocating** — `Api::TournamentsController#index` (82% ruby, 607k objects),
  `ToursController#tournament_players` (73%), `ToursController#league_players` (66%),
  `Api::LeaguesController#index` (61%). This is the signature `SlotsController#index` had before §7's
  fix: barely any `db`, hundreds of thousands of objects. Suspect N+1s that the query cache already
  absorbs — they cost ActiveRecord overhead, not database time, so `db` stays low and hides them.
- **Database-bound** — only `Api::PlayersController#stats`, at 53%. It is also the one endpoint here
  where reading the SQL is the right first move.

`Devise::SessionsController#create` sits at 94% ruby and is **not** a defect: that is bcrypt, slow on
purpose.

Admin actions running inside a web request and holding a Passenger worker: `ToursController#inject_scores`
median **10.9 s**, max **35.7 s**, and 7.2M allocations at p95 — three orders of magnitude above any user
request on the list. These belong in a job, not a request.

A long window flattens a bimodal endpoint, so check per-day before concluding anything moved.
`SlotsController#index` reads as a calm 339 ms p95 over 14 days; by UTC day it is:

```
11-28  227   11-30  216   12-02  240   12-04  202   12-06  225   12-08    605   12-10  1,705
11-29 1,300  12-01  215   12-03  288   12-05  237   12-07 1,351  12-09  1,490
```

Quiet days sit near 220 ms; eurocup days are five to eight times that. The 14-day p95 is a blend of two
populations and describes neither. (The fix is committed but **not deployed** — these are all "before".)


### `SlotsController#index`: diagnosed

The 21× spread between p50 and p95 is not variance, it is two different code paths. `#index` branches
on `tour.eurocup?`: the common path renders `lineups/_slot_candidates` for one team's ~26 players, the
eurocup path serializes *every player in the round*. Of 224 tours currently `set_lineup`/`locked`,
**3 are eurocup** — which is the whole of the p95.

Measured on staging against a production copy, tour 25107 (1,059 players), median of 3 runs after a
warm-up, inside `ActiveRecord::Base.cache` so the figures match what a real request sees:

| | duration | query events | reaching the DB |
|---|---:|---:|---:|
| Before | 2,936 ms | 3,000 | 1,314 |
| After | **523 ms** | **12** | 0 (warm) |

Both columns matter. The query cache already absorbed roughly half the repeats — `Season.second_to_last`
is byte-identical every time, so 1,058 of its 1,059 calls never reached Postgres — yet the request
still took 2.9 s, because a cache *hit* is not free: building the relation and instantiating the
result costs ActiveRecord overhead either way. Measuring without the query cache (plain
`rails runner`) overstates the database load and understates nothing; measuring query *events* rather
than DB round-trips is what actually tracks the time here.

Contribution of each fix, measured alone:

| Change | median |
|---|---:|
| baseline | 2,781 ms |
| preload `player_season_stats` (+ hoist the season it needs) | **615 ms** |
| national-kit map only | 2,584 ms |
| hoist `Season.second_to_last` only | 2,431 ms |

Three N+1s, all in the serializer path:

1. **`Season.second_to_last` called once per player** — 1,059 query events, almost all served by the
   query cache but costing the overhead anyway. `Player#stats_price` looked it up inline although it
   is constant for the whole request. → `Current.price_season`.
2. **`player_season_stats` loaded per player** — 1,059 queries, every one of them reaching the
   database. Not in the `includes`, and `stats_price` filtered it with `where(season:, tournament:)`,
   which bypasses a preloaded association even when one is present. → `stats_price` now uses the
   loaded association when the caller preloaded it, and `SlotsController` preloads it.
3. **`NationalTeam.find_by(code: nationality)` per player** — 874 query events.
   `Player#national_kit_path` falls back to it whenever `national_team_id` is nil, which is most
   players. It is *not* an association, so `includes(:national_team)` cannot preload it. →
   `Current.national_kits`, the whole 86-row table as a `code => path` hash.

The common path is healthy by comparison: 40 queries, 97–451 ms for a 26-player team.

**Fixed 2026-12-10** in `app/models/current.rb` (new), `Player#stats_price` /
`Player#national_kit_path` and `SlotsController#round_players`. Equivalence was checked per player
across all 1,059 in the round before and after: zero differences in price, zero in kit path. Keeping
`.last`'s semantics mattered — on an unordered relation it means *highest id*, so the in-memory
branch takes `max_by(&:id)`, not the first match.

> `stats_price` feeds auction bidding (`PlayerBidsController`, `AuctionRounds::Manager`,
> `AuctionBids::LineupGenerator`), so the two branches must agree exactly; that is what the
> equivalence check above was for, and why `Current` is used rather than a class-level memo — the
> executor resets it between requests, jobs and rspec examples, where a class memo would go stale
> the day a new season is created.

> Numbers in this section came from `rails runner` benchmarks on staging after the 2026-12-10
> production restore, counting `sql.active_record` notifications. The "all three fixes" row simulates
> the fixes in the benchmark; it is a measurement of the approach, not of shipped code.

### `ToursController#show`: diagnosed

The largest single consumer of server time in the application — 1.06M requests and 66 hours over 14
days, 48% of it view rendering. Measured on staging against the production copy, signed in as a real
league member, median of 5–7 requests after a warm-up.

**The page renders itself twice.** `show.html.haml` builds the desktop layout and then `_mob_show`
builds the mobile one; both DOM trees are in the response and CSS hides one. Renders per request:

| partial | times |
|---|---:|
| `_stats_section` | 2 |
| `_auction_badge` | 2 |
| `standings/_table` | 2 |
| `_league_links` | 2 |
| `_fanta_round` (fanta tours) | 2 |

Self time per template — the time inside that template, excluding nested ones. It *includes* queries
fired from the template, which is why the sum exceeds lograge's `view`, since that subtracts db:

| mantra tour, 8 teams (130 ms request, 87 ms of self) | ms | | fanta tour, 36 teams (378 ms, 263 ms) | ms |
|---|---:|---|---|---:|
| `_left_nav` | 17.5 | | `_fanta_round` (×2) | 149.0 |
| `_right_nav` | 16.2 | | `_left_nav` | 48.2 |
| `_stats_section` (×2) | 11.8 | | `_mob_header` | 25.1 |
| `_auction_badge` (×2) | 9.9 | | `_right_nav` | 9.5 |
| `_mob_header` | 8.2 | | `_league_links` (×2) | 8.5 |
| `standings/_table` (×2) | 8.1 | | `_stats_section` (×2) | 8.2 |
| `_league_links` (×2) | 5.9 | | | |

Two things follow. The **second copy costs 20% of render time on mantra and 28% on fanta**, and the
reader sees exactly one of the two. And the **navigation chrome is half the page**: `_left_nav` +
`_right_nav` + `_mob_header` is 42 ms of 87, identical for every viewer of a league, and present on
*every* page — the same 42 ms sits inside `LeaguesController#show`, `LineupsController#show` and
`MatchesController#show`, another 199,000 seconds per fortnight between them. `_left_nav` scales with
how many teams the viewer has, since it draws a crest per team: 17.5 ms for one user, 48.2 for another.

**There is no fragment caching anywhere in `app/views`**, and `config.cache_store` is commented out in
both environments with no Redis or Memcached gem, so Rails falls back to the file store in `tmp/cache`.

Queries per request: 77 for an 8-team league, 170 for a 36-team one.

`LeaguesHelper#user_team_by_league` memoizes with `||=`, which never caches a `nil` answer, so for a
viewer with no team in the league every one of `_right_nav`'s 17 calls and `_auction_badge`'s 4 goes
back to the database. Patched in-process and re-measured: **−7 queries, and no change in time**
(−5% mantra, +1% fanta, inside the noise) — single-row indexed lookups are cheap. Worth fixing as
tidiness, not as an optimisation. The latent bug beside it is the real one: the memo **ignores the
`league` argument**, so a page rendering two leagues would hand the second one the first one's team.

> Not yet fixed. Estimated upside of caching the chrome and removing the duplicate render is roughly
> half the view time — ~45 ms off a 193 ms median, about 15 of the 66 hours — but that is an estimate
> from the self-time split, not a measurement of a built change.

### `Api::TournamentsController#index` and `WelcomeController#index`: fixed 2026-12-20

Both were the same bug, and the lograge line said so if read closely: `allocations=568435
duration=537.86 **view=4.5**`. Four milliseconds of rendering inside half a second.

`Tournament.with_clubs` was written as `includes(:clubs, :leagues).where.not(clubs: { id: nil })`.
A `where` on the joined table forces `includes` to become an `eager_load`, so every call
instantiated every club, every league and every national team as Active Record objects. Nothing
read them: `Player::SeasonStats` and `Stats::Creator` feed the scope into `by_tournament` and want
ids, `ApplicationHelper#active_tournaments` renders a name and a logo, and `TournamentSerializer`
touches clubs only when the caller passes `?clubs=true` — which, over 6,655 calls in the fortnight
to 2026-12-15, **not one caller did**. The `:leagues` half was read by nobody in any mode.

An INNER JOIN drops a tournament with no clubs by itself, so `joins(...).distinct` replaced it and
`where.not(id: nil)` went away. Measured on production, before and after the deploy:

| | before | after |
|---|---:|---:|
| `/` (landing) | 797 ms, 565,313 alloc | **20.5 ms, 6,923** |
| `/api/tournaments` | ~500 ms, 568,400 alloc | **10.2 ms, 4,035** |
| `ApplicationHelper#active_tournaments` | 372.8 ms, 134,835 alloc | **5.7 ms, 829** |

The landing page's `db_runtime` fell from 123 ms to 8.8 with it: two eager-load joins of 75 ms each
simply stopped happening.

Two things worth keeping from how this was found. **`render_layout.action_view` is a separate
event** — a profiler subscribing only to `render_template|partial|collection` sees the templates sum
to 15 ms against a `view_runtime` of 164 and looks for a phantom. And **the local figure was
misleading**: `layouts/application.html.haml` calls `query_diet_widget if Rails.env.development?`,
which made the layout look like the culprit on a laptop. The honest numbers came from running the
probe on the production box in the production environment.

One estimate here was wrong and is worth recording as such. From the 372.8 ms the scope cost against
the page's 792.9, it looked as though only 47% was explained and ~420 ms of other Ruby remained to
hunt. After the deploy the whole page is 20.5 ms. The eager-loaded objects were costing work
downstream of the call that measuring the call alone could not see.

### Queries that were asked more than once: fixed 2026-12-20

Three pages profiled on production with a logged-in session, grouping SQL by shape. Every finding
was the same mistake wearing a different hat — something that should have been kept was not.

| page | queries before | repeated shape |
|---|---:|---|
| `MatchesController#show` | 242 | `national_matches ... LIMIT 1` **×93** |
| `TeamsController#show` | 282 | `COUNT(*) FROM round_players WHERE player_id = ?` **×78** |
| any page with the nav | — | one `tours` eager-load **per league of the manager** |

**`Tour#national?`** was `@national ||= tournament_round.national_matches.exists?`. The answer is
`false` for every domestic tour and `||=` never caches a false, so the match page — which asks once
per player through `match_player.lineup.tour` — was told "no" 93 times by 93 queries. Fixed with
`defined?`. `Tour#eurocup?` had the same `||=` and was fixed with it, though it costs no query.

**`Player::SeasonStats#season_matches_with_scores`** returned an unloaded relation, and
`season_scores_count` asks it for `.size` — a `COUNT(*)` on every call, never cached. The team page
calls three such methods per player. Adding `.load` keeps it a Relation, so `season_cards_count` and
`sixty_minutes_plus` still spawn their own `where`, but `.size` now reads records that the very next
line was going to load anyway. A 26-man squad went from **136 queries and 263 ms to 84 and 125**.

**The nav** was the one with reach, because `layouts/_left_nav` renders on every page. It drew a
link per league through `League#active_tour`, resolved from the database once per league.
`preload_nav_teams` now loads `tours: :tournament_round`, and the partial no longer writes
`current_user.teams.includes(league: :tournament)` — **`.includes` on an association spawns a fresh
relation and re-queries, discarding the preload entirely**. `_mob_header` never had that problem: it
uses `current_user.teams.select { ... }`, which filters in memory. A league page for a manager with
26 teams went from **69 queries to 43**.

The `tournament_round` half of that preload is load-bearing and easy to drop by accident.
`active_tour` switches to `earliest_loaded_tour` the moment `tours` is loaded, and that path scores
through `loaded_deadline_key`, which returns `Float::INFINITY` for any tour whose `tournament_round`
is not loaded. Preload `tours` alone and every league in the nav quietly picks a different active
tour. Verified before shipping: **499 league/tour pairs across 25 managers, both paths agreeing on
every one**.

#### What it actually bought, measured on production after the deploy

The scope fix and the query fixes landed on different releases, and they did not land equally.

`Tournament.with_clubs`, deployed 2026-12-20 09:30. First read as hourly medians on the day; these
are the **full UTC days** either side of it, re-measured 2026-12-22, which is the number to trust —
an hourly median on this traffic swings by a factor of ten on its own.

| endpoint | | Dec 16 | Dec 17 | Dec 18 | Dec 19 | **Dec 21** | **Dec 22** |
|---|---|---:|---:|---:|---:|---:|---:|
| `WelcomeController#index` | p50 | 439 | 437 | 443 | 475 | **26** | **26** |
| | p95 | 725 | 1073 | 714 | 791 | **67** | **59** |
| `Api::TournamentsController#index` | p50 | 523 | 546 | 563 | 613 | **17** | **17** |
| | p95 | 1004 | 810 | 986 | 1028 | **151** | **152** |

**p50 fell 18x on the welcome page and 33x on the tournaments endpoint, and held across two full
days.** Dec 20 is left out: the deploy landed at 09:30, so its p50 is already 26 ms while its p95
still carries the morning. Request volume is unchanged either side (≈800–1100/day and ≈140–560/day),
so this is not a traffic artefact.

One tail is left on `Api::TournamentsController#index`: **p95 151 ms against a p50 of 17**, nine
times the median, where before the fix the two sat within a factor of two. Whatever is slow is now
the only thing slow, which makes it worth a look it did not deserve before.

The query fixes, deployed 11:45, removed the queries they were meant to remove and **almost no
time with them**:

| page | queries | total |
|---|---|---|
| `/matches/…` | 242 → **143** | 512 ms → 442 ms |
| `/teams/…` | 282 → **197** | 506 ms → 582 ms |

The arithmetic was there to be read before any of this was written and was not: the profile that
found the 93 `national_matches` calls also priced them at **1.7 ms for all 93 together**. Removing
them saves two milliseconds in five hundred. Loki agrees — `MatchesController#show` sits where it
sat. Full days confirm it: `MatchesController#show` p50 255–271 ms and p95 541–601 ms on Dec 21-22
against p50 210–526 and p95 354–823 across Dec 16-19 — inside the day-to-day noise, no step.

The team page's 78 counts were worth more, 43.5 ms of 506, and are equally invisible. Its p95 reads
worse after the deploy — 1361/1684/1782/1594 ms across Dec 16-19 against 1759 and 2197 on Dec 21-22
— and that is **not a regression**. Broken down by day:

| day | n | dur p50 | dur p95 | db p50 | db p95 | view p50 | view p95 | alloc p95 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Dec 16 | 457 | 565 | 1361 | 178 | 356 | 308 | 999 | 327k |
| Dec 17 | 574 | 447 | 1684 | 122 | 445 | 271 | 1171 | 325k |
| Dec 18 | 711 | 663 | 1782 | 195 | 439 | 398 | 1291 | 326k |
| Dec 19 | 400 | 683 | 1594 | 225 | 406 | 380 | 1151 | 317k |
| Dec 21 | 524 | 630 | 1759 | 182 | 421 | 355 | 1262 | 318k |
| Dec 22 | 768 | 672 | 2198 | 185 | 490 | 392 | 1624 | 329k |

**Allocations per request never move** — 317-329k the whole way, across the deploy — so the request
is doing exactly the work it did before. `db` is flat too. What moves is the view tail, and it moves
with how many team pages are being rendered at once. By 2-hour bucket on Dec 22:

| bucket | site-wide requests | team requests | team p95 | view p95 |
|---|---:|---:|---:|---:|
| 02-04 | 14,939 | 4 | 1 | 0 |
| 04-06 | 15,470 | 13 | 885 | 506 |
| 08-10 | 16,626 | 38 | 848 | 511 |
| 16-18 | 9,737 | 16 | 870 | 522 |
| 10-12 | 19,261 | 245 | 1714 | 1191 |
| 12-14 | 21,497 | 237 | 2676 | 1921 |
| 06-08 | 20,744 | 162 | **3184** | **2515** |

It is not site-wide load: the quietest bucket of the day (9,737 requests) and the busiest (21,497)
both sit at the bottom when few team pages are asked for. It is the page's **own** concurrency —
four to thirty-eight requests render in 850-970 ms at p95, one hundred and sixty or more take two to
three seconds. Dec 22 simply drew the most team traffic of any day in the window (768), which is the
whole of its 2198. Read the daily p95 here as a traffic reading, not a performance one.

**View is 65-80% of it in every single bucket**, from 453/784 in the quiet hours to 2515/3184 in the
worst. That is the number that decides what fixes this page, and SQL is not it.

**Query count and time are different metrics, and only one of them is the goal.** Ninety-three cheap
indexed `EXISTS` cost less than a single bad join. The fixes are still right — less load on the
database, less garbage — but they are not what makes these two pages faster.

What would: on the match page `db` is 95 ms of 442, on the team page 133 of 582. **Three quarters of
both is Ruby and rendering**, which is the same shape as `ToursController#show` above and the same
answer — backlog item 12, caching the chrome, not more query work.

Still open on those pages: `Season.last` runs once per Player instance (28 times on the team page,
1.4 ms) and is left alone — memoising it at class level would outlive a season change, and there is
no cache store configured. `tournament_rounds IN (?)` still runs per player, 27 times for 18.9 ms.
`LineupsController#show` and `ClubsController#show` were not profiled: the paths used in the scan
returned 301, and the former is third by total time in the table above while the latter has the
worst median of all.

## 8. Wiring it up

Both accounts have to be created by a human; neither step below can be done from a session.

### Healthchecks.io — the 16 cron jobs

`config/schedule.rb` holds exactly 16 entries, so the free Hobbyist tier (20 checks) fits with four
to spare:

```
tours:lock_deadline        tours:generate_lineups     tours:auto_close        tours:auto_inject
tours:live_inject          tours:refresh_schedule     notifications:send_pending
tg:send_tour_deadline      tg:send_auction_sales_deadline                     tg:send_auction_round_deadline
tg:send_daily_schedule     transfers:outgoing_active_league                   auction_rounds:process
auctions:start_sales       tmp:cache:clear            standings:refresh
```

1. Create the account and a project. Take the project's **ping key** (Project Settings → Ping key),
   not 16 separate UUIDs — with a ping key the URL is `hc-ping.com/<key>/<slug>`, and `?create=1` on
   the first ping provisions the check.
2. Put the key in credentials under `healthchecks.ping_key` and have `whenever` write it into the
   crontab header with `env :HC_PING_KEY, ...`.
3. Add a job type in `config/schedule.rb` that pings *after* the task, carrying the exit status —
   `/$?` is how Healthchecks learns the run failed:

   ```ruby
   job_type :rake_checked,
            'cd :path && :environment_variable=:environment bundle exec rake :task --silent :output; ' \
            'curl -fsS -m 10 --retry 3 -o /dev/null "https://hc-ping.com/$HC_PING_KEY/:slug/$?"'
   ```

   then call `rake_checked 'tours:live_inject', slug: 'tours-live-inject'`. Use `;` and not `&&`, or
   a failing task never pings at all and the check only ever reports "late".
4. Set each check's period and grace in the UI. That is the actual configuration — the ping is just
   plumbing, the grace window is what defines "late".

**The caveat that matters.** This catches *did not run* and *crashed*. It does **not** catch *ran and
did nothing*, which is the failure we actually had: `standings:refresh` exited 0 on every one of the
20 days the league tables were frozen, because both the fetch and the parse are rescued into
`Rails.logger.warn`. A green check would have sat there the whole time.

So two of the tasks need to be taught to fail before their check means anything:

- `standings:refresh` — exit non-zero when it wrote 0 rows across every tournament.
- `tours:live_inject` — exit non-zero when it reports `with_data: 0` inside a live window.

Everything else is adequately covered by its exit status.

### Sentry — back end

1. Gems `sentry-ruby` and `sentry-rails`.
2. A DSN per environment in credentials (`production.sentry.dsn`, `staging.sentry.dsn`).
3. `config/initializers/sentry.rb`, mirroring what `config/initializers/rollbar.rb` already does for
   release tagging — `Fanta::Release.revision` as `release`, `enabled_environments` limited to
   production and staging, `send_default_pii = false`.
4. **`traces_sampler` is not optional.** Every plan, free or paid, carries 5M spans a month, and one
   transaction is worth tens of spans. At 6.6M requests/month even a 1% sample lands somewhere
   between 1.3M and 3.3M spans depending on how many each transaction holds, which is most of the
   quota for a 1-in-100 view of the traffic. Start at 0.5%, give the endpoints of §7 their own higher
   rate, and watch the quota for the first week rather than trusting the arithmetic.
5. Repoint the six Rollbar call sites — `Tours::LiveInjector` (×2), `Tours::ScheduleRefresher`,
   `TelegramBot::Sender`, `Scores::Injectors::BaseSource`, `Scores::ScrapeAlert` — onto
   `Sentry.capture_exception(e, extra: {...})` and `Sentry.capture_message(msg, level: :warning)`.
   Five spec files stub `Rollbar` and move with them. Only then drop `gem 'rollbar'`,
   `config/initializers/rollbar.rb` and the credentials entry.
6. Errors are 5k/month on Developer against a handful a day, so the headroom is real — but a loop
   could still burn it, which is what `before_send` is for. Overage cannot surprise you with a bill:
   pay-as-you-go is a paid-plan feature, so on Developer the excess is simply dropped (§4).

### Sentry — front end

This is the half that has never existed, and the one that would have caught the blank-page incident:
a stale `runtime.js` threw `__webpack_require__.h is not a function` on every React page while Rails
served HTTP 200 around it, so nothing server-side saw anything wrong.

7. `@sentry/react`, initialised in `app/client/entry/client-bundle.ts` before
   `ReactOnRails.register`. There is no SSR — the views call `react_component("App")` with no
   `prerender` — so the client bundle is the only place it needs to go.
8. A **separate Sentry project** from the back end. A browser DSN is public by design and the quotas
   should not be shared.
9. Pass the build identifier in rather than hard-coding it: `Fanta::Release::VERSION` through a
   `data-` attribute or a `window` global (`app/client/declaration/window.d.ts` already types those).
10. **Upload source maps or skip the whole exercise** — a minified stack trace names no file of ours.
    `@sentry/webpack-plugin` in the shakapacker config, with `SENTRY_AUTH_TOKEN` present at build
    time. Note the bundle is built on the deploy box during `assets:precompile`, so that is where the
    token has to be.
11. Leave `replaysSessionSampleRate` at 0. Session Replay is 50/month on the free tier — turn it on
    deliberately while chasing something, not as a standing setting.

## 9. `pg_stat_statements` — what the request logs cannot see

Enabled on production 2026-12-23 with `CREATE EXTENSION pg_stat_statements`. The library was
already in RDS's `shared_preload_libraries` and had been collecting since **2026-05-28**; only the
view was missing, so switching it on handed over 209 days of history at once.

**It answers a question lograge cannot.** lograge records `db` as *time*, and the time looks healthy
— `TeamsController#show` sits at 180 ms p50. It does not record *bytes*, and the bytes are the
problem: production ships **24.6 billion rows over 209 days, ~118 million a day**, and the AWS bill
noticed before any dashboard did (see `docs_local/AWS_COSTS.md` — cross-AZ transfer at
126-157 GB/day).

Two statements are 44% of every row that leaves the database:

| | rows | share | calls | rows/call |
|---|---:|---:|---:|---:|
| `SELECT results.* WHERE league_id IN (…)` | 6.36 bn | **25.8%** | 20.7 M | 307 |
| `SELECT teams.* WHERE league_id IN (…)` | 4.59 bn | **18.6%** | 20.6 M | 223 |

Their call counts match almost exactly because **one preload issues both**:
`ApplicationController#preload_nav_teams`, which runs on every HTML request of every signed-in user
and pulls `:results` and `:teams` for each of that user's leagues.

```ruby
associations: { teams: { league: [:tournament, :division, :season, :results, :teams,
                                  { tours: :tournament_round }] } }
```

**What those rows are for is a boolean.** `LeaguesHelper#league_link` asks `league.results.any?` to
choose a link target, and `user_team_by_league` wants one team. The `results` table is 7,821 rows
and 10 MB in total; this re-reads it roughly 800,000 times. One grouped
`Result.where(league_id: ids).distinct.pluck(:league_id)` answers the same question in ~20 integers.

Note what this means for fragment caching: it skips *rendering*, not a preload that already ran in
the controller. Caching `standings/_table` leaves every one of those bytes on the wire.

**`results` is the expensive one, and width is why.** At **1313 bytes per row across 18 columns** it
is six times `teams` (239 B) and fourteen times `tours` (95 B). 6.36 bn rows over 209 days at that
width is **≈40 GB/day — about a third of the entire cross-AZ transfer, from a single `SELECT *`
answering `.any?`.** That estimate turned out to be **half** the real figure, for the reason given
just below: a 209-day average is history, and traffic had grown. Measured: ≈87 GB/day.

Also worth a look: `SELECT clubs.* WHERE clubs.reserve_club_ids != $1` returns **350 of the 448
clubs, 2.7 M times** (~13 k/day). That is the 136 sequential scans per minute visible in
`pg_stat_user_tables`, and no index helps a query that returns most of the table.

**Read cumulative figures with care.** They span 209 days and are dominated by behaviour already
fixed — `Tour#national?`, the nav preload and the dashboard serializer all shipped inside that
window. A two-minute delta of `pg_stat_user_tables` on 2026-12-23 put `tournament_rounds` at
**16× below** its 209-day average. A snapshot of the top 60 statements is kept at
`docs_local/pss_snapshot_20261223.json`; diff against it rather than quoting the totals.

**Measured 2026-12-27. The saving is ≈100 GB/day, not the ≈45 GB/day predicted.** The fix shipped
in two releases, which is what makes it possible to price each half separately:

| release | change | deployed |
|---|---|---|
| `20261224122609` | `:results` out of `preload_nav_teams` | 2026-12-24 12:26 |
| `20261225203033` (`0dbe7e7`) | the league's `:teams` out as well | 2026-12-25 20:30 |

Note the release names: the working tree carried the `:results` edit a day before `0dbe7e7`
committed it, so `REVISION` does **not** identify which release changed behaviour. Read the
deployed `application_controller.rb` under `releases/*/`, not the SHA.

RDS `NetworkTransmitThroughput` for `mantra-production`, over the same hours of day (13:00–20:00
UTC) so that neither the evening peak nor the Christmas lull is being compared against itself.
`NetworkReceiveThroughput` — the queries going *in* — is the control, and it is flat:

| date | state | out | in | out per in |
|---|---|---:|---:|---:|
| 2026-12-22 | both preloads | 2.13 MB/s | 0.059 MB/s | 36.0× |
| 2026-12-23 | both preloads | 1.76 MB/s | 0.058 MB/s | 30.3× |
| 2026-12-25 | `:results` gone | 0.65 MB/s | 0.050 MB/s | 13.0× |
| 2026-12-26 | both gone | 0.59 MB/s | 0.058 MB/s | 10.2× |

Inbound traffic on 12-23 and 12-26 is identical to three decimals, so the outbound figures need no
correction at all: **1.76 → 0.59 MB/s, −101 GB/day**, amplification cut from 30× to 10×. Splitting
it on the 12-25 row gives **≈ −87 GB/day for `:results`** and **≈ −14 GB/day for `:teams`**. Against
a Nov cross-AZ line of $38.34, that is ≈$30/month — though the 12-29 cutover into `eu-west-1a`
takes the whole line to zero regardless.

**A second instrument agrees, which is why this is worth believing.** The statement's own row
counter moved 43,225,827 rows between the 12-23 snapshot and 12-27; essentially all of that
predates the 12-24 deploy, i.e. 0.707 days, giving 61.1 M rows/day × 1313 B = **80.3 GB/day**.
Bytes on the wire and rows in `pg_stat_statements` were counted independently and land within 8%
of each other.

**What the statement does now.** A 17.7-minute delta on 2026-12-27, two controls first:

| statement | +calls |
|---|---:|
| `BEGIN` — control, cannot stand still on a live site | **3,112** |
| `SELECT tours.* WHERE league_id IN (…)` — control, same preload, left in place | **1,995** |
| `SELECT teams.* WHERE league_id IN (…)` — removed | **0** |
| `SELECT results.* WHERE league_id IN (…)` — removed | **2** |

`teams` stopped dead. `results` is down from ≈190 k calls/day to **163 a day, a 99.9% cut** — but
it did not stop, and the earlier note here claiming "no entry at all" was an artefact of matching
on a freshly created `queryid`. The original entry is still there with `stats_since` of
2026-05-28, and still moves.

**The residual has a name, and it is the same bug one floor up.**
`Api::LeaguesController#filtered_leagues` preloads `:results` for every league in the list, and
`LeagueBaseSerializer#results` returns `nil` unless `instance_options[:results]` is set — which
`#index` never sets. The only consumer is `league_link`’s `league.results.any?`: full rows for a
boolean again. Those 2 calls carried 4,036 rows, **2,018 rows per call** against the nav’s 307,
because this one widens the `IN` list to a whole season of leagues at once. It is also on a
`skip_before_action :authenticate_user!` endpoint, so anonymous visitors pay for it too. The same
`distinct.pluck(:league_id)` fix applies.

**Two traps cost four attempts at this measurement, and both produce confident nonsense.**

*A deploy creates new `queryid`s.* The entries for these statements were re-created at 12:29:44,
the moment Passenger restarted, while the pre-deploy entries stayed frozen at their old totals.
Diffing against a queryid captured before a deploy therefore shows **zero movement on everything**,
which reads exactly like "the site is idle". Match on query text and `stats_since`, not on a
queryid you wrote down yesterday.

*One `queryid` has several rows.* `pg_stat_statements` keeps a row per (userid, dbid, queryid), so
`WHERE queryid IN (…)` returns several rows per statement and any code that indexes them by queryid
silently keeps whichever came last. Here that was a near-idle row, and `BEGIN` appeared frozen at
8.5 M while the real figure was 52 M. **Always `SUM(calls) … GROUP BY queryid`.**

The control is what saved this: `BEGIN` cannot stand still on a live site, and Loki put 1,893
signed-in requests in the fifteen minutes the counters claimed were empty.

**No migration, deliberately.** The extension is an operations tool that no application code
references, and a migration would run it on every developer machine and in CI. It propagates on its
own through `bin/db_pull`, whose dump carries `CREATE EXTENSION`; verified on a scratch database
that it creates cleanly on local PostgreSQL 18 even with an empty `shared_preload_libraries`, where
it simply sits inert. A database built from `db:schema:load` will not have it, which is correct.
Re-run the `CREATE EXTENSION` by hand if production's database is ever rebuilt from schema rather
than restored from a snapshot.

## Sources

- [sentry.io/pricing](https://sentry.io/pricing/) — plans, quotas, pay-as-you-go rates
- [Sentry Rails SDK](https://docs.sentry.io/platforms/ruby/guides/rails/) and
  [tracing guide](https://docs.sentry.io/platforms/ruby/guides/rails/tracing/)
- [Grafana Cloud free tier](https://grafana.com/products/cloud/free-tier)
- [Healthchecks.io pricing](https://healthchecks.io/pricing)
- [AppSignal pricing review](https://cubeapm.com/blog/appsignal-pricing-review/) (third-party;
  AppSignal's own plans page was unreachable)
