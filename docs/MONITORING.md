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

### AppSignal is off for reasons already recorded

See the backlog entry: the push key is rejected, the dashboard is unreachable, and the key leaked
into git history before 2026-11-24 so it cannot be rotated without the account. Not a candidate for
revival on its own merits; see the pricing note in §4 for why it is a poor fit regardless.

The gem still loads in every process. Each of the 16 cron rakes boots Rails once a minute and writes
`Not starting, not active for production` into `log/appsignal.log` for its trouble.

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

1. **A Grafana dashboard for request latency**, with the layer split of §5 level 1 on it. Nothing to
   deploy — the data is already in Loki. This answers "what is slow" and "in which layer" today, and
   it is how the §7 N+1 was found.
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

## Sources

- [sentry.io/pricing](https://sentry.io/pricing/) — plans, quotas, pay-as-you-go rates
- [Sentry Rails SDK](https://docs.sentry.io/platforms/ruby/guides/rails/) and
  [tracing guide](https://docs.sentry.io/platforms/ruby/guides/rails/tracing/)
- [Grafana Cloud free tier](https://grafana.com/products/cloud/free-tier)
- [Healthchecks.io pricing](https://healthchecks.io/pricing)
- [AppSignal pricing review](https://cubeapm.com/blog/appsignal-pricing-review/) (third-party;
  AppSignal's own plans page was unreachable)
