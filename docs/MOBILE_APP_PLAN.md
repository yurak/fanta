# Plan: Token Auth + Flutter App v1

> Self-contained handoff. Everything needed to start is in this file — no external context required.
> Written 2026-07-29 against branch `staging` @ `0c256dcd`.
> Revised 2026-08-01 against `staging` @ `b10f6dc`: the Leaderboard feature (#549) merged after the
> first draft — it adds a **public** `api/leaderboard#index`, accounted for below.
>
> **Decision (2026-08-01): build a native Flutter app.** A PWA over the existing React SPA was
> weighed as the cheaper read-only path and rejected — see B0.
>
> **Status, re-verified 2026-12-31.** Part B is largely built and Part A has not been started.
> The app lives in a separate private repository, `BohdanChaban/mantra-flutter-app`, 24 commits
> deep: every read-only screen of B3 exists except the login, and the models are generated from
> `openapi/swagger.yaml` into `packages/mantra_api` as B2 asks. What is missing is sign-in and
> everything downstream of it. Two decisions since this was written change Part A — see
> **Decisions taken since** below. Everything else here describes the state in July; verify file
> references before acting, this document ages and the code moves.

## Decisions taken since

**2026-12-28 — the read API stays public.** New `/api/*` read endpoints ship with
`skip_before_action :authenticate_user!`, like every other read endpoint the app uses. A3 below
proposes closing them; that is deferred, not cancelled. The reason is that the app attaches no
token at all, so gating an endpoint means the screen built on it cannot ship — and the web has no
ownership check either (any signed-in user reads any team, any tour), so the wall this removes is
registration, not privacy. What to close is decided after the app can sign in. The in-game
secrecy gates are a separate thing and stay: anything a manager must not see before a deadline is
withheld on `Tour#deadlined?`, as `Tours::MatchRows`, `Tours::LineupRows` and `Teams::MatchRows`
already do.

**2026-12-31 — a bearer token of our own, and the web auth path is not touched at all.**
`devise-jwt` is not installed and the Devise session is not borrowed either. Two earlier drafts of
this section proposed each in turn; both are superseded.

*The principle.* The web and the app share no authentication path, so "no impact on the web" is
something the diff shows rather than something this document argues. No Devise setting changes —
in particular `config.navigational_formats` stays at its default and the whole `*/*` problem
below disappears on its own, because a failed `/api/*` authentication never reaches Warden's
failure app once the API renders its own 401.

*Why the earlier drafts were wrong.* Signing in through `/users/sign_in` meant a cookie jar in
Dio, a CSRF token handed out before the POST, a hard two-week lifetime (`config.remember_for` and
the session store's `expire_after` are both `2.weeks`, `extend_remember_period` off), and a
Devise config change whose blast radius covers the browser. It also bought a login that only
unlocks reading — and reading is public, so it bought nothing a user would notice.

### A6. What the app actually signs in for

The public read endpoints stay public. Sign-in exists for the endpoints that are already written,
already behind `authenticate_user!`, and have no screen in the app yet:

| endpoint | what it gives |
|---|---|
| `GET /api/dashboard` | my teams and their rounds — this is the app's home screen |
| `GET`/`PUT /api/team_order` | the order of my teams |
| `/api/wishlists`, `/api/wishlist_players` | the wishlist |
| `/api/leagues/:id/auctions/:id/drops` | auction drops |
| `/api/players/stats_export` | CSV — keep it out of the app, as risk 4 below already says |

Then phase 2: setting a lineup. Its server side is already proven by the MCP work — reuse
`Lineups::Validator`, `Lineups::Saver` with its `FOR UPDATE` on the tour row, and the
check → code → save handshake. `/api/lineups` wires those up; it does not write its own.

### A7. The token

**Built on branch `api-token-auth`.** The mechanism is the one written for MCP — a random token,
stored only as a SHA-256 digest, carried in `Authorization: Bearer`. No gem, no cookie jar, no
CSRF on sign-in, no forced re-login every fortnight. It is written out fresh rather than reused:
`User.for_mcp_token` and friends live on `mcp-my-lineups`, which is not merged, so there is
nothing on `staging` to extend. When that branch lands, its single `users.mcp_token_digest`
becomes one more row in `api_tokens` rather than a second mechanism.

Generalise it from a column to a table, because MCP's single `users.mcp_token_digest` is
admin-gated and holds exactly one token:

```
api_tokens: user_id, digest (unique), name, platform, os_version, app_version,
            last_used_at, expires_at
```

`platform`, `os_version` and `app_version` are what the app reports about itself at sign-in.
`app_version` is the most useful of the three and the reason the other two are worth having beside
it: without it a bug report cannot be placed against a build, and there is no way to tell how many
people a forced upgrade would strand. `platform` and `os_version` answer when the minimum OS can
safely be raised, which is otherwise guessed. All three are telemetry rather than credentials, so
an unexpected value is trimmed and stored, never a reason to fail a sign-in.

**No device identifier, deliberately.** `identifierForVendor` on iOS and `ANDROID_ID` on Android
buy nothing here — the `api_tokens` row *is* the device identity — while handing us a key that
links separate accounts to one person, which is its own line on both stores' privacy forms. iOS
`name` is usually the owner's given name ("iPhone Богдана") and must not be sent at all; it may
only seed the editable device label locally. The advertising identifier needs an ATT prompt and a
privacy manifest entry for an app with no ads. Screen metrics belong in aggregate analytics, not
on a session row, and locale and time zone already live on `users`.

Everything here is linked to an account, so it lands in the "linked to you" column of Apple's
App Privacy answers and Google Play's Data safety form, and
`app/views/welcome/privacy.html.haml` needs a line about it — it says nothing today.

One row per device. The phone and the tablet are independent, one can be signed out without the
other, settings can list them, and `last_used_at` gives a sliding expiry. A second digest column
on `users` is half a day cheaper and hits a wall on the second device.

Lifetime: no hard expiry, slide on `last_used_at`, expire after 90 days unused. **A password
change revokes every token** (`User#revoke_api_tokens`, on `saved_change_to_encrypted_password?`)
— otherwise "I changed my password" does not evict a stolen phone.

Every request carries the token, so writing `last_used_at` on each one would turn every read into
a write. `ApiToken#touch_usage` therefore writes at most once an hour (`TOUCH_INTERVAL`); the
expiry only has to be accurate to within that. The device name the app sends is trimmed to the
column rather than refused — a phone model long enough to overflow it is not a reason to fail a
sign-in.

### A8. The sign-in endpoint, isolated by construction

**Built.** `Api::SessionsController < ActionController::API`. Not
`ActionController::Base`: that class is what brings the session, the cookies, the CSRF filter and
the Warden failure app, and none of them should be anywhere near this.

```
POST   /api/session   { email, password }  → { token, user }
GET    /api/session    Bearer              → { user }, or 401 if the token is gone
DELETE /api/session    Bearer              → revokes that one token
```

`GET` is for the **second** launch, not the first. The app comes back with a token in
`flutter_secure_storage` and has two questions before it can draw anything: is this still good,
and who am I. Without it the app can only infer the first from the status code of some unrelated
call, and cannot answer the second at all — `/api/dashboard` carries no identity, only
`meta.time_zone`. It is not throttled: checking a 256-bit token is not a credential guess. It does
count as a use, so the sliding expiry moves; otherwise an app opened once a week would still lapse
at ninety days. Its 401 body is the one the rest of `/api` answers with, so the app needs a single
handler for a dead token whichever call hit it.

Check with Devise's own primitives but not its controllers: `valid_password?`, then
`active_for_authentication?` — `:confirmable` is on, so an unconfirmed account gets its own clear
answer rather than "wrong password". An unknown email and a wrong password must return the **same**
401 body, or the endpoint is a user-enumeration oracle. Registration and password reset stay on
the web behind a deep link; `:confirmable` needs the mailbox anyway.

### A9. Accepting the token on `/api`

**Built.** `Api::ApplicationController` stays on `ActionController::Base` — the React SPA calls
these same endpoints with its cookie and must keep working. The filter is not renamed: eighteen
controllers carry `skip_before_action :authenticate_user!`, so `authenticate_user!` is
**overridden** instead, which leaves all eighteen untouched.

```ruby
def current_user
  bearer_user || super
end

def authenticate_user!(*)
  return if current_user

  render json: { errors: [{ key: UNAUTHORIZED_KEY, message: UNAUTHORIZED_MSG }] },
         status: :unauthorized
end
```

Rendering the 401 here is the whole isolation guarantee: Warden's failure app is never reached,
so `navigational_formats` has no say over `/api/*` and needs no edit.

Two details that are easy to get wrong:

- **CSRF.** `ActionController::Base` under `load_defaults 8.1` demands a token on every non-GET
  (the strategy really is `:exception` here — checked), which would reject `team_order#update`,
  `wishlists#update`, `wishlist_players` and `auction_drops#update` from the app. The exemption
  hangs on `verified_request?` returning true when `bearer_user` is present — that is, **only when
  a bearer token actually authenticated somebody**, never on the header merely being there, which
  would be a CSRF bypass: a forged bearer plus the victim's cookie would authenticate through the
  session with the check switched off. Forgery protection is off in the test environment, so the
  three examples covering this turn it back on for the duration.
- **Order.** `bearer_user` before `super`, never the other way round, so a request carrying a
  token can never pick up a stray session.

### A10. Throttling, which the sign-in endpoint creates the need for

An open sign-in endpoint with no throttling is a brute-force target we create ourselves. No gem is
needed: Rails 8.1 ships `ActionController::RateLimiting`
(`actionpack-8.1.4.1/lib/action_controller/metal/rate_limiting.rb`), so `rack-attack` is not part
of this plan.

```ruby
rate_limit to: 20, within: 5.minutes,  name: 'ip',
           by: -> { request.remote_addr },
           with: -> { too_many_requests(60) }

rate_limit to: 5,  within: 15.minutes, name: 'account',
           by: -> { params.dig(:user, :email).to_s.downcase.strip },
           with: -> { too_many_requests(900) }
```

Two limits because they catch different attacks: by address, one host working through passwords;
by email, a spread-out attempt on one account that the address limit never sees. Twenty in five
minutes is deliberately generous — behind NAT one address is a whole office or mobile carrier.
The answer is `429` with `Retry-After` and the same error body the rest of the API uses.

**Key it on `request.remote_addr`, not `request.remote_ip`.** Measured on production
2026-12-31: `X-Forwarded-For` and `X-Real-IP` appear **nowhere** under `/etc/nginx`, and
`mantrafootball.org` resolves straight to the instance (`46.137.168.55`) with no CDN in front.
`remote_ip` consults `X-Forwarded-For` first and returns the first non-private address it finds
there, so a client can send its own header and get a fresh "address" on every request, which
resets the counter. `remote_addr` is the peer address of the TCP connection, which Passenger hands
over directly and which cannot be forged. That is only true while nothing proxies in front of
nginx; put a CDN there and this inverts — then `remote_addr` is the CDN and the header is what
matters.

**The counter has to be shared.** Production runs **three** Passenger processes, so a per-process
counter would give an attacker three times the budget. The default `Rails.cache` serves: no
`config.cache_store` is set in `production.rb`, so it is `FileStore` under `tmp/cache`, and its
`increment` goes through `lock_file` → `flock(File::LOCK_EX)`, which is atomic across processes on
one machine. Measured on production, not assumed: `Rails.cache` is `FileStore` there and
`increment` on an absent key returns 1, then 2. Two consequences: `tmp` is a plain directory
inside the release, not a symlink into `shared`, so counters reset on every deploy — harmless for
sign-in — and the files accumulate, which the new instance has room for (38 G free of 46 G). The
store is pinned to a constant (`RATE_LIMIT_STORE`) so the limit does not change meaning if
someone later sets `config.cache_store`, and so a spec can clear it.

**In development the throttle does nothing, by design of the environment.**
`development.rb` sets `:null_store` unless `tmp/caching-dev.txt` exists, and `NullStore#increment`
always returns nil, which `rate_limiting` reads as "under the limit". Touch that file before
trying the throttle by hand locally, or it will look broken when it is not.

**The web sign-in is throttled too, on the same budget.** Both controllers include
`SignInThrottle`, which pins `scope: 'sign-in'`, so one counter covers `/users/sign_in` and
`POST /api/session` together — throttling them separately would hand an attacker the sum of the
two, and the web form is the easier of them to point a script at. There was no attack running
when this was written: 16 POSTs from five addresses in the fourteen hours to 2026-12-31 13:47 UTC.

**The filter has to be prepended, and this is not a detail.** On the web path the sign-in does not
happen in `Devise::SessionsController#create` at all: `ApplicationController`'s first filter is
Devise's `authenticate_user!`, and on a `create` request `allow_params_authentication!` has already
been set, so that filter authenticates **from the posted params**. A throttle registered with a
plain `before_action` runs after it, and then refuses a request that is already authenticated —
the 302 and the alert go out and the session is established anyway. The first version of this did
exactly that, and the spec that checked the redirect passed. `prepend: true` fixes it; the spec
now asserts on `request.env['warden'].user`.

**Do not reach for Devise `:lockable` instead.** It locks an account after N failed attempts,
which lets anyone lock anyone else out by typing their email with a wrong password — it trades
password guessing for denial of service against real users. Throttling does not have that problem.

### The `*/*` finding, kept for the record

Measured against staging on 2026-12-31, before the design above made it moot:

| request | result |
|---|---|
| `GET /api/dashboard`, `Accept: */*`, not signed in | `302` → `/users/sign_in` |
| `GET /api/dashboard`, `Accept: application/json` | `401` + JSON |
| `POST /users/sign_in`, JSON, no CSRF token | `302` → `/` in 7 ms |

`config.navigational_formats` is the list of request formats Devise answers with a redirect rather
than a 401. It is commented out at `config/initializers/devise.rb:266` and therefore at the gem's
default, which in Devise 4.9.4 is `["*/*", :html, :turbo_stream]`
(`devise-4.9.4/lib/devise.rb:222`). `Accept: */*` resolves to `request.format.ref == "*/*"` — the
string, measured, not `:html` — so it matches and the client gets a login page. The third row is
CSRF: `ActionController::InvalidAuthenticityToken` is rescued at `ApplicationController:8` into
`session_expired`, which redirects to root; the 7 ms is a request that never reached the database.

Should this ever need fixing for its own sake, the value is `[:html, :turbo_stream]`. **`[]` is not
the shortcut** — it would stop the web redirecting a logged-out visitor to `/users/sign_in`. And
**`[:html]` is not it either**: the commented line at 266 predates Devise 4.9, so copying it drops
`:turbo_stream` and Turbo Stream requests start getting 401s. turbo-rails 2.0.23 is in the bundle.
A request-format-scoped custom `failure_app` remains the option if the body must differ per
format. None of this is needed for the app.

It changes nothing for a browser navigation, which sends a real `Accept: text/html,...`. What does
change: anything sending `Accept: */*` to a protected page — curl, uptime checks, a bare jQuery
`$.ajax` — gets 401 where it used to get the login page's HTML. That is the intended direction, but
any legacy script reading that response as HTML should be checked.

The second is CSRF: `ActionController::InvalidAuthenticityToken` is rescued in
`ApplicationController:8` into `session_expired`, which redirects to root — that is the 7 ms, the
request never reaches the database. A JSON sign-in therefore needs either a token handed out
first or a session endpoint that does not take part in CSRF. Prefer the second and keep it
sessionless and cookieless on the way in, the way `McpController` does.

Consequences to carry into the app: it needs a cookie jar with persistent storage (`pubspec.yaml`
today has neither `dio_cookie_manager` nor `flutter_secure_storage`), and sign-in lasts **two
weeks** — `config.remember_for` and the session store's `expire_after` are both `2.weeks`, with
`extend_remember_period` off, so the password is asked for again a fortnight after each login.
That is the trade for skipping A1's sliding re-issue (risk 1 below); it is acceptable for a
browsing app and is the thing to revisit if the app ever sets a lineup.

## Goal

Two linked pieces of work:

1. **Authentication** for the Rails API, so a mobile client can sign in. A1-A4 below are the
   original `devise-jwt` design; since 2026-12-31 the chosen path is a bearer token of our own,
   on the pattern already shipped for MCP — see A6-A10 under *Decisions taken since*. A1-A4 are
   kept for the parts that still apply, chiefly A4's versioning and A5's specs.
2. **Flutter app v1** — a read-only companion app built on the endpoints that already exist.
   Largely built; see Part B.

---

## Current state (verified 2026-07-29)

### The API is fully anonymous

`app/controllers/api/application_controller.rb:3` declares `before_action :authenticate_user!`, but
every concrete API controller skips it:

| Controller | Skipped actions |
|---|---|
| `api/results_controller.rb` | `index` |
| `api/player_bids_controller.rb` | `show` |
| `api/leagues_controller.rb` | `index`, `show` |
| `api/teams_controller.rb` | `index`, `show` |
| `api/seasons_controller.rb` | `index` |
| `api/tournaments_controller.rb` | `index` |
| `api/round_players_controller.rb` | `index`, `meta` |
| `api/players_controller.rb` | `index`, `show`, `stats`, `stats_export` |
| `api/divisions_controller.rb` | `index` |
| `api/leaderboard_controller.rb` | `index` — **merged in #549 after the first draft** |

`rack-cors` is not installed, so browsers block cross-origin JS reads — but server-side scraping
(`curl`, scripts) is unrestricted. `GET /api/players/stats_export` returns a whole season of player
stats as CSV, anonymously.

### The API is read-only

Routes live in `config/routes.rb:177`. The `api` namespace has **no** `POST`/`PATCH`/`DELETE` —
only `index`/`show` plus `players#stats`, `players#stats_export`, `round_players#meta`.

### Auth is session-cookie only

`app/models/user.rb:4` — `devise :database_authenticatable, :confirmable, :registerable,
:recoverable, :rememberable, :trackable, :validatable`. No `devise-jwt`, no `doorkeeper` in the
Gemfile. `:confirmable` matters: unconfirmed users cannot sign in. (`:rememberable` is a no-op for a
token client — remember-me is a cookie mechanism; harmless to leave. `:trackable` bumps
`last_sign_in_at` only on the sign-in dispatch, not per request — fine.)

`Api::ApplicationController#disable_http_cache` already sends `Cache-Control: no-store` on every API
response, so there is no server cache for the app to worry about; any offline/ETag caching is a
client-side concern and out of v1 scope.

### What has an API vs what does not

React pages (all under the `react_application` layout): `leagues#index`, `players#index`,
`players#leagues_list`, `players#show`, `results#index`, `round_players#index`, `leaderboard#index`
(added in #549). These are the API-backed screens. Note the manager profile (`users#show_manager`,
linked from the leaderboard) is server-rendered haml with no API.

Everything else in `app/views/` is haml with server-rendered forms — including the core weekly
actions: **`lineups`** (setting a squad), `auctions` / `auction_rounds` / bid submission,
`substitutes`, `transfers`, `tours`, `matches`, `joins`, user profile. **None of these have any
API.** They are out of scope for v1 and are the bulk of a future phase 2.

No server-side code consumes our own API (only external fotmob calls in
`app/services/tournament_rounds/fotmob_parser.rb` and friends).

### Response contract already in use

Collections (`Api::ApplicationController#response_options`):

```json
{ "data": [...], "meta": { "size": 120, "page": { "per_page": 25, "total_pages": 5, "current_page": 1 } } }
```

Errors (`Api::ApplicationController#not_found`):

```json
{ "errors": [{ "key": "not_found", "message": "Resource not found" }] }
```

### Client param encoding

`app/client/api/axios.ts` sets `baseURL = "/api"` and serialises params with
`qs.stringify(params, { arrayFormat: "brackets", encodeValuesOnly: true })`. Filters therefore
arrive as `filter[club_id][]=1&filter[position][]=Dc`, ordering as `order[field]`/`order[direction]`.

---

## Part A — Token authentication (Rails)

### A1. Install `devise-jwt` — DEFERRED (2026-12-31, see *Decisions taken since*)

Chosen over a hand-rolled token table so Devise stays the single source of truth for passwords.

Revocation strategy — pick **Denylist**:

- *JTIMatcher*: a `jti` column on `users`, no extra table, but signing out on one device kills
  tokens on all of them.
- *Denylist*: a `jwt_denylists (jti, exp)` table; revokes only the token used. Phone + tablet +
  web at once is a normal scenario, and JTIMatcher breaks it.

`config/initializers/devise.rb`:

```ruby
config.jwt do |jwt|
  jwt.secret = Rails.application.credentials.devise_jwt_secret_key
  jwt.dispatch_requests   = [['POST',   %r{^/api/v1/auth/sign_in$}]]
  jwt.revocation_requests = [['DELETE', %r{^/api/v1/auth/sign_out$}]]
  jwt.expiration_time = 30.days.to_i
end
```

Use a **dedicated** secret in credentials. Do not reuse `secret_key_base` — rotating one must not
invalidate the other.

**Token lifetime — sliding re-issue instead of a hard 30-day expiry.** A companion app is opened
weekly; a fixed 30-day token logs everyone out roughly monthly (see Risk 1). Full refresh tokens
are out of v1 scope, but a cheap middle ground avoids the forced logout without that machinery: on
any authenticated request, if the token is within ~7 days of `exp`, re-issue a fresh JWT in the
`Authorization` response header and have the Dio interceptor persist it. Revocation still works via
the Denylist. This is a few lines, not a refresh-token subsystem.

**Denylist grows and is not self-pruning.** `jwt_denylists (jti, exp)` accumulates a row per
revoked (or, with sliding re-issue, per superseded) token. `devise-jwt` never deletes expired rows.
Add an index on `jti` and a periodic cleanup (`DELETE FROM jwt_denylists WHERE exp < now()`), e.g. a
daily rake/cron task alongside the existing schedule in `config/schedule.rb`.

### A2. Auth endpoints

`Api::Auth::SessionsController` + `Api::MeController`:

| Method | Path | Behaviour |
|---|---|---|
| `POST` | `/api/v1/auth/sign_in` | `{email, password}` → 200 + user payload; JWT in the `Authorization` response header |
| `DELETE` | `/api/v1/auth/sign_out` | revokes the token (Denylist) |
| `GET` | `/api/v1/me` | current user, their teams, settings |

Handle `:confirmable` explicitly: an unconfirmed account must return 401 with a **distinct error
key**, so the app can say "confirm your email" rather than "wrong password".

**Make auth *failures* return JSON, not just the success path.** `Api::ApplicationController <
ActionController::Base`, so a failed `sign_in` (wrong password, unconfirmed) goes through Devise's
default Warden **failure app, which redirects to `/users/sign_in` (HTML)** — the client gets a 200
with an HTML body, exactly the debugging trap noted in A3. The "distinct error key" above is only
reachable once this returns JSON.

Do it with a **scoped custom `failure_app`** that emits `401 { errors: [...] }` only for JSON/API
requests and delegates to Devise's default for everything else. **Do not** reach for the one-line
`config.navigational_formats = []` — that flag is global and would make Devise answer *HTML* auth
failures with a bare 401 as well, breaking the existing web flow where a logged-out visitor to a
protected page is redirected to `/users/sign_in`. That regression hits current web managers, not
just the API — which is why the fix must be request-format-scoped, not a global toggle.

**CSRF applies to `sign_in` from day one.** `POST /api/v1/auth/sign_in` is itself a write on an
`ActionController::Base` subclass, so `protect_from_forgery` will reject it. Add
`protect_from_forgery with: :null_session` (or `skip_forgery_protection`) to the auth controller
now — this is not a "when write endpoints arrive" concern (A3.5); the auth POST *is* the first write
endpoint.

Registration and password reset: v1 deep-links to the website. Both flows already exist for web
with mailers and confirmation; duplicating them in the app is a lot of work for little gain.

### A3. Close the API — PARTIALLY DONE (2027-01-01), the rest held

Step 1 below is done (in `api-token-auth`, by overriding `authenticate_user!` rather than renaming
it — 18 controllers carry `skip_before_action :authenticate_user!` and renaming the filter would
have touched every one). `devise-jwt` is dropped; the bearer path is `ApiToken`.

**Closed on 2027-01-01**, on the product owner's call, picking from the full list below:

| Controller | Why |
| --- | --- |
| `api/auctions#index` | the web's `auctions` is behind a login |
| `api/auction_purchases#index` | same page |
| `api/auction_sales#index` | same page |
| `api/player_bids#show` | the web's `player_bids` is behind a login |

The app reads the three auction endpoints, so those screens now need an account. They answer with
`RequestFailure` (`mantra-flutter-app`), which turns a 401 into "Sign in to see this page" and a
way in, rather than printing a `DioException` at the reader.

**Held, deliberately, on the same call:** leagues, results, teams, transfers, tours, matches,
tournaments, divisions, round_players, players#show/stats, seasons. They stay open until there is
a reason to move them.

**The app gates at start anyway (2027-01-01, product call).** The two decisions are independent:
the server still serves those reads to anyone, and the app simply refuses to show anything before
a sign-in. `gateRedirect` in `lib/api/auth_controller.dart` is the whole rule, and the splash
awaits `AuthController.ready()` so a returning reader never sees the login flash past. Two traps
came out of it, both fixed rather than discovered later:

* A 401 on a screen used to push the login over a reader the app still counted as signed in, and the
  gate bounced them straight back to the same refusal. `RequestFailure` now ends the session
  instead, which is what a dead token means.
* `sessionEpochProvider` is bumped on sign-in and sign-out, and `apiProvider` watches it, so no
  screen keeps data — or an error — from the previous session. The auth chain deliberately does
  NOT watch it: a rebuilt `AuthController` would re-run its restore and blink the gate.

**Do not close `api/wishlists#show` or the web's `wishlists#show` without reading this.** The skip
is not an oversight: `wishlists.shared` is a real boolean with a toggle in the React client, and
`Wishlist#readable_by?` is `shared? || owned_by?`. The public `show` is what makes a shared
wishlist link open for a logged-out visitor; a wishlist that is not shared is already refused. The
endpoint leaks nothing its owner did not publish, and closing it kills the feature. It was raised
as a candidate on 2027-01-01 and held for exactly this reason.

**This stage and the API lockdown are the same edit to the same controller. Do them together.**

`devise-jwt` registers a warden strategy for the `user` scope, so `current_user` resolves from
either the session cookie (web SPA) or an `Authorization: Bearer` header (app). That means one
guard serves both clients.

Steps:

1. In `app/controllers/api/application_controller.rb`, replace `before_action :authenticate_user!`
   with a guard that renders JSON instead of redirecting. Devise's default redirects to
   `/users/sign_in`, which axios follows and receives HTML with status 200 — confusing to debug.

   ```ruby
   before_action :authenticate_api_user!

   def authenticate_api_user!
     return if user_signed_in?

     render json: { errors: [{ key: UNAUTHORIZED_KEY, message: UNAUTHORIZED_MSG }] },
            status: :unauthorized
   end
   ```

2. Remove `skip_before_action :authenticate_user!` from all 9 API controllers listed above.

3. Remove `skip_before_action :authenticate_user!, only: %i[index leagues_list]` from
   `app/controllers/players_controller.rb:2`.

   **Consequence, confirmed with the product owner on 2026-07-29: `/players` goes behind login.**
   Without this you get a broken half-state — the HTML renders for anonymous visitors while every
   `/api` call returns 401. Checked: no public view links to `/players`; the only links are in
   `app/views/layouts/_left_nav`, `_right_nav`, `_mob_header`, which already render for signed-in
   users only.

4. Leave public: `welcome`, `articles`, `links`, `subscriptions`, `weekly_teams#show`,
   `users#show_manager`. Plain haml, no `/api` calls.

   **Decide on the Leaderboard — it postdates this plan (#549) and is currently public.**
   `/leaderboard` is a React page backed by `api/leaderboard#index`, and the "Rankings" link renders
   for everyone (`_left_nav`, `_mob_header`). It is a browsing screen exactly like `/players`, so the
   **default is to close it the same way** — remove the `skip_before_action` on
   `api/leaderboard_controller.rb` and put the page behind login. Keep it public **only** on an
   explicit product call (e.g. an open, shareable/SEO rankings page). Either way, move the **page and
   its API together**: a public page whose `/api` call 401s (or vice versa) is the broken half-state
   from step 3.

5. CSRF: not an issue for today's read-only API (GETs are not checked). When write endpoints
   arrive, Bearer-authenticated requests must bypass it —
   `protect_from_forgery with: :null_session` in `Api::ApplicationController`.

**Known gap, accepted deliberately:** login stops anonymous scripts, not a registered scraper.
Signup is open, so anyone can create an account and pull the same data — and a token is *easier*
to automate than a cookie, so this gets more relevant once Part A ships. The real second layer is
per-user/IP rate limiting on `/api/*` (`rack-attack`) with a stricter cap on `stats_export`. Not
scoped here; raise it with the product owner separately.

### A4. Freeze the contract before the app ships — NOT DONE

`swagger/v1/swagger.yaml` exists and the Flutter client is generated from a copy of it, but
`config/routes.rb` has no `v1` namespace: every endpoint is still served at unversioned `/api/*`.
This matters at store release, not before — once a build is in a store the contract it was
compiled against cannot be withdrawn.

Once the app is in the stores, old versions live on phones for months and a serialiser change
breaks them. While there is still only one consumer:

- Move the API under **`/api/v1`** (routes + `app/client/api/axios.ts` `baseURL`). Cheap today,
  painful in a year. This is a **namespace move, not controller duplication** — one set of
  controllers stays; only the path (and `baseURL`) changes.

  **Cutover caveat — dual-route alias.** A hard move makes `/api/...` 404 immediately; a browser
  still holding the *old* SPA bundle keeps calling `/api` and breaks until the tab reloads. To make
  the switch seamless, route **both** `/api/v1` and `/api` to the same controllers for a release or
  two, then delete the `/api` alias. Keep it DRY — define the resources once and mount them under
  both scopes rather than copy-pasting the list:

  ```ruby
  api_routes = proc do
    resources :players, only: %i[index show] do
      get :stats, on: :member
      get :stats_export, on: :collection
    end
    resources :leagues, only: %i[index show] do
      resources :results, only: [:index]
      resources :teams, only: [:index]
    end
    # ... seasons, tournaments, round_players, leaderboard, etc.
  end

  scope '/api/v1', module: 'api', as: 'api_v1', &api_routes  # canonical
  scope '/api',    module: 'api', as: 'api',    &api_routes  # temporary alias — remove after cutover
  ```

  Controllers stay in `Api::` (`module: 'api'`), so nothing moves on disk. Drop the unversioned
  `/api` scope once old SPA sessions have cycled out — leaving it forever recreates the "implicit,
  unversioned path" the whole step exists to retire.
- Treat the `data`/`meta` shape above as a frozen contract.
- Add `rescue_from ActiveRecord::RecordNotFound` to `Api::ApplicationController` returning JSON 404.
  Today only the manual `not_found` exists, so some paths fall through to an HTML error page.
- **Complete the OpenAPI spec and make it the contract of record.** `swagger/v1/swagger.yaml` already
  exists (rswag, generated by `rake rswag:specs:swaggerize` from `spec/requests/api/*_spec.rb`) but
  covers only some endpoints — e.g. `api/leaderboard` was documented in #549, but the app-consumed
  players/leagues/results/round_players paths must all be covered before the app ships. This same
  spec is the input for the Dart client codegen in B2, so gaps here become hand-written drift there.

### A5. Specs

Request specs for: successful sign-in, wrong password, unconfirmed account, sign-out revoking the
token, Bearer access to an existing endpoint, and 401 JSON for an anonymous request.

Note the existing suite: all 10 files in `spec/requests/api/` currently make **zero** `sign_in`
calls, so closing the API turns them all red. Add `login_user` (already defined in
`spec/support/auth_helper.rb`) to each, and update the anonymous cases in
`spec/requests/players_spec.rb` to expect a redirect to sign-in.

---

## Part B — Flutter app v1

**Built, as of 2026-12-31** — in `BohdanChaban/mantra-flutter-app`, package `mantra_flutter_app`,
branch `master`. B1 and B2 are done bar the auth interceptor: Dart + Flutter with `dio`,
`go_router`, `flutter_riverpod` and `built_value`, and the client generated from
`openapi/swagger.yaml` into `packages/mantra_api` by `tool/generate_api.sh` rather than written by
hand. Of B3, every screen but the login exists — players with filters, the player card, leagues
with their table and squads, the team page and its four tabs, the round players list, the tour
page in both modes, the match page, divisions, the managers' leaderboard and the league auction
pages — plus a light/dark theme the reader can pin and a language switcher. There are no images:
club crests are drawn as tiles from the club's own colours and initials, which settles most of
Part C by construction.

**Not built:** the login screen, the `Authorization`/cookie half of B2, push notifications (named
in B0 as the reason to go native at all; `pubspec.yaml` carries no dependency for them), and B5.
The API base URL defaults to staging and a production build must pass
`--dart-define=MANTRA_API_BASE_URL=https://mantrafootball.org`.

### B0. Why native (decision 2026-08-01)

Two cheaper paths were weighed and rejected:

- **WebView wrapper** — rejected: `viewport` meta exists only in `react_application.html.haml`, so
  the legacy `lineups`/auction pages render at 980px and scale down (details in B4). A wrapper would
  look worse than mobile Safari.
- **PWA over the existing React SPA** — the honest cheap option for a *read-only* v1: the SPA is
  already responsive, so a manifest + service worker gives an installable, offline-capable app with
  zero model duplication and no store overhead. Rejected in favour of native for: real push
  notifications (deadline/auction reminders — the actual retention hook), first-class store presence,
  and a foundation for the phase-2 write flows (lineups, bids) that a browsing PWA would not shorten.
  Accepted cost: a separate Dart codebase and models that must track the API (mitigated by codegen —
  B2).

### B1. Skeleton

Dart + Flutter. `dio` (HTTP), `flutter_secure_storage` (JWT in Keychain/Keystore), `go_router`
(navigation), `freezed` + `json_serializable` (models), `riverpod` (state). Two flavours: staging
and production.

### B2. API layer, mirroring `app/client/api`

- Dio interceptor attaches `Authorization: Bearer`; on 401 it clears the token and routes to login.
  It must also **read a refreshed `Authorization` header off responses and persist it** — that is the
  client half of the sliding re-issue in A1.
- **Generate the models and client from the OpenAPI spec, don't hand-write them.** With A4's
  `swagger/v1/swagger.yaml` complete, run `openapi-generator` (dart-dio target) so the Dart types
  track the Rails serialisers automatically; hand-written `freezed` models silently drift when a
  serialiser changes. The serialisers in `app/serializers/` (`Player`, `PlayerBase`, `PlayerStats`,
  `PlayerSeasonStat`, `League`, `LeagueBase`, `Result`, `Team`, `TeamSlim`, `Season`, `Tournament`,
  `Division`, `RoundPlayerStats`, `Club`, `LeaderboardEntry`) are the reference for what the spec must
  cover — not the thing to transcribe by hand.
- **Easy day to lose:** match the `qs` bracket encoding described above. Configure Dio with the
  equivalent of `ListFormat.brackets`, otherwise filters are silently ignored by
  `Api::PlayersController#filter_params`. (Codegen may not get this right on its own — verify.)

### B3. Screens — exactly the pages that already have an API

1. **Login** — the only one still missing, and the only one that waits on Part A
2. **Players** — list with filters (tournament, club, position, league, price, score, minutes,
   teams count), sorting, pagination → `/api/v1/players`
3. **Player card** + per-season stats → `/api/v1/players/:id`, `/api/v1/players/:id/stats`
4. **Leagues** — list → `/api/v1/leagues`; table → `/api/v1/leagues/:id/results`;
   squads → `/api/v1/leagues/:id/teams`
5. **Team** → `/api/v1/teams/:id`
6. **Round** — player scores for a round, filters and deadline state →
   `/api/v1/tournament_rounds/:id/round_players` and `.../meta`
7. **Switchers** for season and tournament → `/api/v1/seasons`, `/api/v1/tournaments`
8. **Rankings** (managers leaderboard) — metric tabs (win rate / avg score / titles / matches),
   tournament filter → `/api/v1/leaderboard`. Added in #549; include it in v1 since the endpoint,
   pagination and filters already exist. Tapping a manager deep-links to the web profile
   (`users#show_manager` is server-rendered, no API — same deep-link pattern as registration in A2).

### B4. Explicitly out of scope for v1

Setting a lineup, auction bids, transfers, applying to a tournament. No endpoints exist for any of
it. Position v1 honestly, internally and in the store listing: **a companion app for browsing**,
not a replacement for the site. The manager's main weekly action stays in the browser until phase 2.

A note on why a WebView wrapper is not the shortcut it looks like: `viewport` meta exists **only**
in `app/views/layouts/react_application.html.haml:5`. The legacy `application` layout has none, so
those pages render at 980px and scale down — and the legacy pages are precisely `lineups` and the
auction. A wrapper would look worse than mobile Safari. (Separately tracked as the Viewport
Migration item in `docs/BACKLOG.md`.)

### B5. Release

Developer accounts (Apple $99/yr, Google $25 one-off), icons, screenshots, privacy policy. App
Store rejects thin website wrappers; a native v1 does not fall under that rule.

Part C must be settled before this step: both stores require that shipped content be owned or
licensed, and the imagery this app would carry is neither.

---

## Part C — image rights, before anything reaches a store

**Settled in the app, 2026-12-31.** The first option below was taken, and taken on the client
rather than in the serializers: the app ships no imagery at all — no player photos, no kits, no
club crests. A club is drawn as a tile from its own colours and initials (`lib/widgets/club_tile.dart`),
team logos being the one exception. So the serializers were never varied by client, and the
question that remains is only the third one under *What to decide before Part B*: whether the 27
competition logos committed under `app/assets/images/tournaments/` stay in the repo — they do not
reach the app, so this is now a web-side question with no deadline. The "unofficial, not
affiliated" notice is still worth adding before a store listing.

**Not legal advice.** This section states what the app would ship and how the stores handle
complaints, so the question can be put to a lawyer with the facts already gathered. Audited
2026-11-04. It is listed as Part C but it **gates submission**, so decide it before Part B is built
rather than after.

### What we would be shipping

The images are not hotlinked from anyone — they sit in our own S3 bucket (`Player::BUCKET_URL`,
from `Rails.application.credentials.aws[:bucket_url]`) or inside the repo. We distribute copies, so
the position is a publisher's, not a linker's.

| what | where it comes from | whose rights |
|---|---|---|
| player photos | `Player#avatar_path` → `player_avatars/`, `#profile_avatar_path` → `players/` | photographer/agency copyright **and** the player's image rights |
| club crests | `Club#logo_path` → `club_logo/` | club trademark, plus copyright in the artwork |
| kits | `Club#kit_path`/`#profile_kit_path`, `NationalTeam#kit_path`/`#profile_kit_path`, `Player#national_kit_path`, `MatchPlayer#kit_path` | trademark and design rights |
| competition logos | `Tournament#logo_path` → `app/assets/images/tournaments/*.png` — **27 files committed to the repo** | league trademark |
| team logos | `Team#logo_path` — `logo_url` uploaded by the manager, else our `default_logo.png` | ours or the user's; a moderation question, not a rights one |
| user avatars | `User#avatar_path` | ours |
| flags | `flag-icons` gem | free licence, national flags are not protected |
| names, fixtures, statistics | our database | facts, not copyrightable |

Twelve serializers carry these fields. Note that `logo_path` appears 15 times across them but
covers **three different owners** — club, competition and team — so a blanket strip of `logo_path`
would also remove the manager-uploaded team logos, which are not a problem. `ClubSerializer`
carries `logo_path`, `kit_path`, `profile_kit_path`; `TournamentSerializer` carries `logo_path`;
`TeamSlimSerializer` carries the harmless one.

The sharpest of these is the **player photos**: two independent claims stack on one file, and there
is no informational argument for them — they make the product look better, nothing else. Crests
used to identify a real club have at least a nominative-use argument in some jurisdictions. Names
and statistics are safe on their own.

### Why a store is not a website

On the web a complaint reaches the host, the image comes down, and that is the end of it.

In a store the complaint reaches Apple or Google, and the unit they act on is **the whole app**.
Apple's App Store Review Guidelines §5.2 (Intellectual Property) requires that an app ship only
what you made or licensed, and names trademarks explicitly; Google Play has an equivalent
Intellectual Property policy. Both run complaint forms for rights holders.

Review itself is unlikely to catch this — a reviewer does not verify licences for football crests.
The realistic sequence is a complaint months later, the app pulled with little warning, and
repeated strikes escalating to the developer account. What is lost is distribution, ratings and
search position, none of which come back with the image.

An app is also an easier target than a site: it sits in a searchable catalogue under a named
publisher. And this product takes money — there is a fees page (`app/views/welcome/fees.html.haml`)
and card payments through Monobank are on the backlog — which removes most non-commercial
arguments.

### Options

**Neutral imagery in the app, real names everywhere.** Cheapest, and most of it already exists:
`avatar.png`, `default_logo.png`, `kit_default.png` and `kit_small_default.png` are already in
`app/assets/images/` and already wired as the `onerror` fallback in the HAML views and in the React
`ClubLogo`. Replacing a crest with the club's colours and initials is what many fantasy apps do for
exactly this reason. Because the Flutter client reads the same API, this is a server-side decision
— the serializers can return the neutral asset to the mobile client and the current one to the web,
keyed on the API version or the token's client claim. Nothing in the app needs to know.

**Licence the set.** Opta/Stats Perform and the leagues themselves sell data-plus-imagery packages.
It settles the question outright and costs accordingly.

**Middle path: keep crests, drop player photos.** Removes the stacked claim — agency copyright plus
personality rights — which is the weakest ground, and keeps the app recognisable. The crests remain
an exposure, reduced but not gone.

A visible "unofficial, not affiliated with any club or league" notice is worth adding whichever way
this goes. It addresses confusion about origin; it does not cure copying.

### What to decide before Part B

1. Which of the three options, per image class. The answer changes the serializers, not the app.
2. If neutral imagery: whether the web keeps the current images, which means the serializers need
   to vary by client rather than simply change.
3. Whether the 27 competition logos committed under `app/assets/images/tournaments/` stay in the
   repo at all — unlike the S3 images, these ship inside the application bundle.

---

## Sequencing

Rewritten 2026-12-31. Part B was built first and without auth, which the original order did not
foresee; what is left runs in this order.

1. ~~The `api_tokens` table and its model (A7), with the throttles of A10.~~ **Done**, branch
   `api-token-auth`.
2. ~~`Api::SessionsController` on `ActionController::API` (A8), and the bearer path plus the CSRF
   condition in `Api::ApplicationController` (A9).~~ **Done**, same branch: 55 examples over the
   model, the two session endpoints, the throttles, the bearer and cookie paths, both absent, and
   a non-GET with a bearer but no CSRF token.
3. ~~The login screen in the app, the token in `flutter_secure_storage`, the Dio interceptor and
   the 401 handler that routes back to login.~~ **Done**, `mantra-flutter-app` on `master`:
   `lib/api/auth_repository.dart` (token store, the three device columns, the failure mapping),
   `lib/api/auth_controller.dart`, `lib/screens/login_screen.dart` built from `devise.scss`, the
   bearer interceptor on every request in `lib/api/api_client.dart`, and the account row in the
   burger menu. 16 examples in `test/login_test.dart`, driven through a fake `HttpClientAdapter`
   so the real interceptor is under test.

   The 401 handler is only half of what this step asked for: `AuthRepository.restore` drops a
   token the server refuses at cold start, but no interceptor yet catches a 401 arriving
   mid-session. Nothing the app reads today is behind the gate, so there is no path that produces
   one; it belongs with step 4, where the first authenticated screen is.
4. ~~The dashboard screen — the first thing signing in is good for.~~ **Done** (2027-01-01),
   `mantra-flutter-app`: `lib/api/dashboard_repository.dart` and `lib/screens/dashboard_screen.dart`,
   mirroring `app/client/pages/Dashboard/Dashboard.tsx` card for card. It is the app's LANDING
   screen — the first branch of the shell, first entry in the burger menu, and what the splash
   warms up — so `homePath` is `/dashboard`, not `/leagues`. 15 examples in `test/dashboard_test.dart`.

   Two things came out of building it.

   * **Deadlines needed the `timezone` package.** The payload's `meta.time_zone` is the manager's
     own IANA zone, chosen at sign-up, and Dart's `DateTime` can only offer UTC or the phone's.
     Rendering in the phone's would have repeated exactly the mistake the web page's own comment
     warns against. An unknown zone name falls back to the phone's rather than taking the card down.
   * **The blocks link by ID, not by the payload's `path`.** Those paths are the web's routes
     (`/tours/:id`); the app nests the same pages under the league. The match block carries no id
     of its own and so is the one thing on the card that does not lead anywhere.

   The 401 handler this step inherited from step 3 is in: `lib/widgets/request_failure.dart`.
   It does NOT push the login — it calls `signOut()` and lets the gate route, because pushing
   `/login` over a reader the app still counted as signed in is a loop.

   **And a gate that never wakes looks exactly like no gate at all.** The redirect read
   `signedInUserProvider`, a derived Riverpod `Provider` that nothing WATCHES, so `ref.read` of it
   handed back the value computed while the reader was still signed in: after a sign-out the
   redirect re-ran, saw `signedIn: true`, and left him on the page he had just signed out of —
   while `gateRedirect` returned `/login` for that exact path when asked directly. Read the
   `StateNotifierProvider` itself in a redirect, never a derived provider with no listeners, and
   assert on where the ROUTER ended up (`test/gate_test.dart`), not on what the rule returns.
5. A4's `/api/v1` namespace — before a store build, not before the login works.
6. B5 and the store accounts.

Deferred, each with its own trigger: the REST of A3 (its auction and player-bid rows were closed
on 2027-01-01) once there is a signed-in app whose screens would survive the gate; `/api/lineups` on the MCP services when the app should write; push notifications
whenever retention becomes the point rather than browsing. `devise-jwt` is not deferred, it is
dropped.

The original ordering, kept because it still describes the token path: **A1 → A2 → A3** block
everything, **A3 goes together with the API lockdown** rather than after it, Part B can start once
A2 gives it something to log in against, and **Part C is decided before Part B is built** because
it lands in the serializers.

## Risks

1. **Token lifetime.** A hard 30-day expiry logs weekly users out monthly. Full refresh tokens are
   out of v1 scope; the chosen mitigation is **sliding re-issue** (A1) — a token near `exp` is
   re-minted on the next request. Keeps the Denylist as the revocation mechanism.
2. **JWT secret rotation** instantly logs out every app user. Keep it separate from
   `secret_key_base`.
3. **Contract lock-in** after store release — the reason for `/api/v1` in A4.
4. **Open signup** limits what closing the API actually buys (see A3): with `:confirmable` a scraper
   must confirm an email, but that is a mild barrier. The sharpest target is
   `GET /api/players/stats_export` (a whole season as CSV). Recommend excluding it from the app scope
   entirely and, separately, rate-limiting it hard (`rack-attack`) or restricting it to moderators —
   the app never needs bulk CSV.
5. **Third-party imagery is a store-level risk, not a page-level one** — see Part C. Player photos,
   club crests, kits and competition logos are all served from our own bucket or the repo. On the
   web a complaint costs one image; in a store it can cost the listing and, repeated, the developer
   account. Decide Part C before building Part B, because the fix lands in the serializers rather
   than in the app.

## Project conventions to follow

See `CLAUDE.md`. Most relevant here:

- Never run `git commit` or `git push` — the user does that.
- Run the full test suite **and** full RuboCop after each task; both must be green.
- i18n: edit `config/locales/{en,ua}.yml`, then `bundle exec i18n export` to regenerate
  `app/client/locales/locales.json` (generated — never hand-edit).