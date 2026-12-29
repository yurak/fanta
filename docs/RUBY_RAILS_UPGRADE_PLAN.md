# Platform Upgrade Plan

Plan for getting off an end-of-life Ruby, an almost-unsupported Rails, an end-of-life Node and —
behind them — an Ubuntu that runs out of support in 2027. First audited 2026-10-04, re-audited and
widened to the server on 2026-11-01.

> **Status 2026-11-24 — phases 1 to 5 are done and in production.** Rails is 8.1.4, Ruby is 3.4.13
> on production, staging and CI, and the five pin sites (seven, as it turned out) all moved. What
> is left is Node 24 (phase 6), the disk (phase 7) and the Ubuntu replacement (phase 8), plus the
> non-deadline items: Passenger 6.0.18 → 6.2.2, the remaining Rails 8.1 framework defaults, and
> the gem catch-up. Each phase below carries a dated note of what it actually cost; read those
> before planning the next one, because the surprises were in sequencing, not in the versions.

- **Rails 8.0.5 → 8.1.4 first, on its own, and now.** Security for the 8.0 series ends
  **2026-11-07**. 8.1.4 declares `ruby >= 3.2.0` and `rack >= 2.2.4`, so it needs neither the Ruby
  bump nor Rack 3. Repo-only: nothing to do on the server.
- **Ruby 3.2.2 → 3.4.x, not 4.x.** 3.4 is in normal maintenance, which is enough, and the stack
  carries gems six years old. 4.0 stays a later hop.
- **Node 20.10.0 → 24.** 20 died 2026-04-30. CI is already pinned to 24; the server is not.
- **Ubuntu 22.04 → 24.04 last, and by replacing the instance, not upgrading it in place.**
- **Scope**: versions and whatever breaks because of them. Opportunistic gem upgrades are listed
  last and are explicitly not part of the deadline work.

## Why now

| | ours | current | support |
|---|---|---|---|
| Rails | **8.1.4** ✅ | 8.1.4 | 8.0 security ended 2026-11-07 |
| Ruby | **3.4.13** ✅ | 4.0.x / 3.4.x | 3.4 in normal maintenance |
| Node | 20.10.0 (2024-01) | 24 LTS / 26 LTS | **20 ended 2026-04-30** |
| Ubuntu | 22.04.3 | 24.04 / 26.04 | 22.04 standard ends 2027-04 |
| Bundler | 2.4.21 | 2.7.x | — |
| Passenger | 6.0.18 | 6.2.2 | open CVEs, apt upgrade only |

Rails and Ruby are now current. **Node is the one still past end of life** and is therefore the
next deadline item. Ubuntu has real runway, which is why it stays last even though it disturbs the
most. Bundler stays at 2.4.21 deliberately — `Gemfile.lock`'s `BUNDLED WITH` pins it, and Ruby
3.4.13 ships 2.6.9 as its default, so both exist side by side and bundler switches itself.

Rails 8.1's own bug-fix window closed 2026-10-10 (security to 2027-10-10), so 8.2 will follow
before long — this is a hop, not a resting place.

## Order, and why

```
1. Rails 8.1      repo only          deadline in 6 days
2. Ruby 3.4       repo + server      already EOL
3. Node 24        server mostly      already EOL
4. Ubuntu 24.04   new instance       deadline 2027-04
```

The OS goes last despite redoing part of steps 2 and 3. A release upgrade replaces glibc and
OpenSSL, so every RVM Ruby, every native gem and Passenger have to be rebuilt against the new
system afterwards — which is most of the server side of the Ruby step, done twice.

That duplication is accepted on purpose: it is about an hour of rebuild, against three components
that are taking no security patches *today* and an OS that is covered until 2027-04. Paying an hour
to fix the live exposure sooner is the right trade. If the OS move slips into 2027 the order should
be revisited, because by then the waste and the risk swap places.

## Current state (audit)

### Repo

- 124 outdated gems. The oldest pins: `sprockets = 3.7.2` (2015 line), `sassc-rails 2.1.2`
  (released 2019-06-18), `sassc 2.4.0` (2020-06-02), `react_on_rails = 13.4` (current 17.x),
  `shakapacker = 7.1` (current 10.3), `bootstrap 4.3.1`, `chartkick 3.4.0`.
- **Rack is held at 2.2.23 by exactly one gem**: `sprockets 3.7.2` requires `rack > 1, < 3`. Nothing
  else in the tree wants Rack 2, and Rails 8.1 does not want Rack 3 — so this is not on the critical
  path.
- `app/assets/config/manifest.js` already exists, so sprockets 3 → 4 is mostly configuration rather
  than a migration, whenever it is picked up.
- `connection_pool` is pinned `~> 2.4` solely because `react_on_rails 13.4.0` breaks on 3.x (the
  comment in the Gemfile says so). Upgrading react_on_rails releases it.
- The Ruby version is written in **five** places, not four as the first audit said:
  `.ruby-version`, `Gemfile` (`ruby '3.2.2'`), `.github/workflows/ci.yml`,
  `config/deploy.rb:44` and — easy to miss — **`Capfile:18`**, which sets `rvm_ruby_version` a
  second time. Miss the Capfile and Capistrano deploys against the old Ruby while every other
  file says otherwise. Also mentioned, but not load-bearing: `README.md:22` and the commented
  Passenger paths in `config/deploy/nginx.conf.example`. `Gemfile.lock` carries it too and is
  regenerated. `.ruby-gemset` is `fanta`.
- **The VCR cassettes are not a problem.** They record `ruby/3.2.2p53` inside the stored
  User-Agent, but `spec/rails_helper.rb:36` sets no `match_requests_on`, so VCR falls back to its
  default of method + URI. Headers are not compared and a Ruby bump will not invalidate them.

### Server

Ubuntu 22.04.3, EC2 `t3.xlarge`, 15 GB RAM, nginx 1.18.0 + Passenger 6.0.18, RVM, OpenSSL 3.0.2.
Postgres is RDS 18.3 and lives outside the box.

- **Disk is the binding constraint, and the only one: 13 G used of 16 G, 3.1 G free.** Largest
  consumers: `/usr` 4.3 G (RVM alone 766 M, holding an unused `ruby-3.0.1` beside `ruby-3.2.2`),
  `/var` 5.2 G (`shared/bundle` 840 M, `shared/log` 186 M, 5 kept releases 314 M), a 2.1 G
  swapfile.
- Nothing else is short. RAM: 2.5 G of 15.8 G in use, swap untouched across 19 days of uptime,
  Passenger capped at a pool of 6 (then 5 processes of ~105 M), so the application topped out
  near 630 M. **Superseded — on Ruby 3.4.13 a worker is ~280 M settled; see Phase 5.** CPU: 15–20% sustained, 15-minute load 1.54 on four cores, no steal, request queue
  empty. Sized on 2026-11-01. Read this before buying a bigger machine — see Phase 8.
- **Node was installed by hand**: `/usr/local/bin/node`, a 96 MB official binary dated 2024-01-06.
  Not apt, not nvm, no `.nvmrc` and no `engines` field in `package.json` — nothing in the repo
  records which Node the server is supposed to run. `yarn` is classic 1.22.21, installed the same
  way. Note that apt also has `nodejs 12.22.9` installed from the Ubuntu archive; it is shadowed by
  `/usr/local/bin` today, and a PATH change during an OS upgrade would silently expose it.
- Deploy builds assets on the server: `Capfile` loads `capistrano/rails` (precompile) and
  `capistrano/yarn` (`yarn install`), so the server's Node is what produces the production bundle.
  CI's Node only ever has to install dependencies and run the suite.
- The real state on the box is small: `shared/public` is 125 M (uploads and system) and
  `shared/config`, 12 K. Everything else under `shared/` is rebuildable. This is what makes
  replacing the instance cheap.

## sassc: measured, and smaller than it looks

`sassc-rails` has not shipped since 2019 and `sassc` since 2020; both wrap libsass, which the Sass
team deprecated. It is a C++ native extension, so it was the obvious candidate to refuse to build on
3.4. Audited 2026-10-04 — the conclusion is that it can simply be replaced, whatever 3.4 does to it.

**Where it is used.** One entry point: `app/assets/stylesheets/application.scss`, served to both
layouts by `stylesheet_link_tag 'application'`. A flat graph — 30 local partials imported one level
deep, plus `bootstrap` (gem 4.3.1), `flag-icon` (gem) and the local `bootstrap-toggle`. 33 files,
18 478 lines. Separately `app/assets/stylesheets/rails_admin/`. No `.sass` indented-syntax files, so
there is no syntax migration.

**Where it is not.** The React side — 66 `.scss` files — already compiles through webpack's
`sass-loader` on the npm `sass` package (dart-sass 1.99), configured for the modern API with
`quietDeps` in `config/webpack/commonWebpackConfig.js`. Half the stylesheets left libsass long ago.

**It already compiles under dart-sass.** Building the real `application.scss` with dart-sass 1.99,
with the actual gem load paths for bootstrap and flag-icon, produces 675 KB of CSS and exits 0. Our
own code contributes exactly three deprecated constructs, all in one function in
`responsive_helpers.scss` (lines 20–22): `type-of` → `meta.type-of`, `unitless` →
`math.is-unitless`, and `/` → `math.div`.

**Replacement: `dartsass-sprockets`.** It keeps the Sprockets integration, the `stylesheet_link_tag`
and — the part that matters — the gem asset paths that make `@import "bootstrap"` resolve at all.
One line in the Gemfile. `dartsass-rails` compiles outside Sprockets into `app/assets/builds` and
would need those gem paths wired by hand; `cssbundling-rails` would reuse the npm `sass` we already
have (one Sass implementation for the whole app, the cleanest end state) at the cost of a build step
in development and deploy. Note that nothing depends on sassc's CSS compressor —
`config.assets.css_compressor = :sass` is commented out in both `production.rb` and `staging.rb`.

**The constraint to carry forward.** With vendor warnings unsilenced the build prints 371
deprecations, nearly all from bootstrap 4.3.1: 122 `@import`, 94 color-functions, 80 global-builtin,
**65 `slash-div`**. Slash division is removed in **Dart Sass 2.0**, so dart-sass must stay `< 2.0`
until bootstrap reaches 5.3 (Phase 9). Everything else is a 3.0 deadline. `quietDeps` hides the
vendor noise, exactly as the React build already does.

## Phases

**Phase 1 — Rails 8.0.5 → 8.1.4.** Independent of everything below; ship it first, the deadline is
2026-11-07. `~> 8.0.0` → `~> 8.1.0`, `bin/rails app:update`, review the generated diff rather than
accepting it, work through deprecations, then move `config.load_defaults` to 8.1 as a separate
commit so a regression can be bisected to the defaults rather than the version. Full suite +
RuboCop at each step. ~1–2 days.

**Phase 2 — Ruby 3.4 dry run.** Scratch gemset, `bundle install`, run the suite. No pins changed, no
commits. Produces the list of gems that actually need attention — in particular whether sassc builds.
Also check the stdlib gems that left the default set in 3.4 (`csv`, `base64`, `mutex_m`, `observer`,
`abbrev`): `base64` is pinned `= 0.1.1` here and should simply be unpinned (0.3.0 is current).
~0.5 day.

**Done 2026-11-20 on branch `ruby-3.4`, against 3.4.13.** Build it with
`rvm install ruby-3.4.13 --with-openssl-dir=/opt/homebrew/opt/openssl@3` — the default attempt picks
up Homebrew's `openssl@1.1` headers and fails. **sassc 2.4.0 builds fine on 3.4**, so the whole
dartsass branch of Phase 3 is moot. Five things actually broke, none of them deep:

- `bootsnap 1.16.0` → `RuntimeError: should not compile with coverage` at boot. Updated to 1.26.2.
- `factory_bot 6.2.1` wants `observer`, gone from the default gems. Added to the dev/test group.
- `webmock 3.18.1` cannot patch httpclient on 3.4. Updated to 3.36.0.
- `httpclient` (pulled in by `telegram-bot`, so a **production** dependency, not dev/test) wants
  `mutex_m`, also gone from the default gems. Without it `require 'httpclient'` raises `LoadError`
  *inside* webmock's adapter, which then fails on a half-built `HTTPClient` with the thoroughly
  misleading `undefined method 'do_get_block' for class 'WebMockHTTPClient'`. Added `gem 'mutex_m'`
  to the main group.
- Seven examples in `spec/services/scores/injectors/fotmob_match_spec.rb`. Not our code: `and_return(123 => {...})`
  passes the hash as *keywords*, `and_return` is `ruby2_keywords`-flagged, and from 3.4 the returned
  hash keeps the flag (3.2 dropped it). The injector's `except!` then empties it, and a flagged empty
  hash splatted through `Type::Serialized`'s `DelegateClass` vanishes entirely, so
  `ActiveModel::Type::Value#changed?` loses its third argument. Fixed by bracing the hash:
  `and_return({ 123 => {...} })`. Also in CLAUDE.md.

Neither of the two behaviour changes the plan warned about (chilled-string warnings, the new
`Hash#inspect` format) produced a single failure.

**Phase 3 — Fix what the dry run found.** Sized by Phase 2, and smaller than first thought now that
sassc is measured: if it fails to build, swap `sassc-rails` for `dartsass-sprockets` and fix the
three deprecated calls in `responsive_helpers.scss`, then a visual pass over the pages. ~0.5–1 day.
Worth doing on its own merits even if sassc survives 3.4 — the gem has been unmaintained for six
years. The `@import` → `@use` migration is a separate, later errand (Dart Sass 3 deadline).

**Done 2026-11-20** — folded into Phase 2 above, and it cost minutes rather than a day. sassc builds,
so `sassc-rails` stays; replacing it remains worth doing on its own merits, but it is no longer part
of this upgrade.

**Phase 4 — Flip the Ruby version.** All five pin sites in one commit — `.ruby-version`, `Gemfile`,
`.github/workflows/ci.yml`, `config/deploy.rb` **and `Capfile`** — plus `README.md` and
`.ruby-gemset` if the gemset is renamed. CI is the gate: it must go green on 3.4 before anything
reaches a server. Watch for the 3.4 behaviour changes that bite quietly — frozen-string-literal
"chilled string" warnings and the changed `Hash#inspect` format (the latter can break specs that
compare inspected output). ~0.5 day.

**Done 2026-11-20, same branch.** Seven sites, not five: the audit's list plus the `ruby-version:`
value **and** the `ubuntu-22.04` justification comment above it in `.github/workflows/ci.yml`, and
the commented Passenger paths in `config/deploy/nginx.conf.example` (harmless in the repo, but the
*real* nginx config on the server names the same path and must be edited in Phase 5).
`.ruby-gemset` stays `fanta`. Two more edits belong here: `.rubocop.yml`'s `TargetRubyVersion: 3.2`
→ `3.4`, which turns on `Naming/BlockForwarding` and `Style/ArgumentsForwarding` (8 offences, all
autocorrected to anonymous `&`), and unpinning `base64` (0.1.1 → 0.3.0) as Phase 2 called for.
Local gate: 5619 examples green, RuboCop clean over 702 files. CI has not run yet.

**Phase 5 — Ruby on the server.** `rvm install ruby-3.4.x`, recreate the `fanta` gemset, then deploy
with `rvm_ruby_version` updated. **Passenger does NOT need rebuilding** — on both boxes it is the apt
package (`libnginx-mod-http-passenger 6.0.18-1~jammy1`) and `passenger_root` is
`/usr/lib/ruby/vendor_ruby/phusion_passenger/locations.ini`, which is Ruby-agnostic; the only
Ruby-bound setting is `passenger_ruby`, and it lives in a *different file* on each box — on staging
`/etc/nginx/conf.d/mod-http-passenger.conf:3`, on production `/etc/nginx/sites-enabled/fanta.conf:7`
(production's `conf.d` copy holds a broken `/usr/local/rvm/rubies` that the site block overrides).
Flip it *after* the deploy has built the bundle under the new Ruby, not before: Passenger spawns the
app with that Ruby, and `Gemfile`'s `ruby '3.4.13'` makes an old bundle refuse to boot.
`passenger` is not a runtime gem — only `capistrano-passenger`, in the dev group.

**Staging was replaced on 2026-12-26**, the same day as the production box and before the cutover —
`54.74.106.206` (Elastic IP), `i-03d4d56d36e0a8a92`, Ubuntu 24.04.5, Ruby 3.4.13 **with YJIT**,
nginx 1.24, Passenger 6.3.1, Node 24.24.0, psql 18.7, Alloy labelled `env="staging"`. The old box
`i-0af45c2a15125c61f` is stopped, not terminated. See `docs_local/NEW_BOX_BUILD.md`.

Worth recording because it undercuts the word "mirrors" below: by 2026-12-26 staging had Passenger
**6.2.2** against production's 6.0.18 and psql 18 against production's 14, i.e. the rehearsal box
had drifted AHEAD of the thing it was rehearsing, and the 6.2.2 upgrade it was meant to prove was
never carried to production. A mirror is a claim that has to be re-checked, not a property a box
keeps.

**Staging first upgraded 2026-11-23** (then `54.171.16.152`, a separate box that mirrored production: Ubuntu 22.04.3,
system RVM in `/usr/local/rvm`, nginx 1.18, one app, Node v20.9.0, 3.8 G RAM). Ruby 3.4.13 built
against the system OpenSSL 3.0.2 with a plain `rvm install` — the `--with-openssl-dir` dance is a
Homebrew problem only. Gemset `fanta` + bundler 2.4.21 in place, and `cap staging rvm:check` now
answers `ruby 3.4.13`. Three things learned:

- **`rvm_type :user` is NOT broken**, contrary to what the audit above implies. Capistrano resolves
  the system RVM anyway, so no `Capfile` change is needed — `~/.rvm` exists for nobody on either box.
- Run the build **detached** (`nohup`/`setsid`): a dropped SSH session killed the first attempt's
  logging, and only the `rvm` log showed it had actually survived and kept compiling.
- Create the gemset **with sudo**. As the login user, `gem pristine gem-wrappers` fails on
  `/usr/local/rvm/rubies/.../plugins` and the gemset is left half-wrapped; `passenger_ruby` points
  into `wrappers/`, so that matters.

Disk was the only real obstacle: 2.1 G free. `rvm cleanup all` (456 M of `src`, 68 M of `archives`),
`~/.cache` (880 M), `~/.npm` and `apt-get clean` freed 1.7 G without touching the 4 G swapfile or
the five kept releases. Expect `shared/bundle` to gain a second tree (`ruby/3.4.0`, ~560 M) on the
first deploy. Free disk first (see
Phase 7) — RVM needs roughly a gigabyte to unpack, compile and populate a gemset, and there is only
3.1 G spare. Removing the unused `ruby-3.0.1` is the obvious place to take it from. Keep the old
Ruby installed until the new one has served a full day, so a rollback is a Passenger restart rather
than a reinstall. Do it outside an auction window — the auction cron (`auction_rounds:process`,
every 2 min) and the live-score pass (`tours:live_inject`, every 12 min) must not be mid-flight.
~0.5 day plus watching.

**Production done 2026-11-24 — and it cost a 12-minute outage, for a reason worth writing down.**

> **The deploy and the `passenger_ruby` flip are one step, not two. Do the flip the moment the
> deploy finishes, before looking at anything else.**

Between them the site is *down*, not degraded: the new release carries `ruby '3.4.13'` in its
Gemfile while Passenger still spawns the old Ruby, bundler's `validate_ruby!` refuses to boot, and
every request is a 500. The giveaway is that `production.log` gets no `Started` line at all — the
app never reaches Rails. Crons keep working throughout and will mislead you, because they take
their Ruby from the release's `.ruby-version`, not from Passenger. What actually blew the window
here was not the mechanics but the order of attention: the deploy had quietly shipped the wrong
commit (unpushed work — Capistrano pulls from GitHub, never from the working copy), and that got
investigated *first*. Restore service, then investigate.

Two more traps met on the day:

- `sed -i.bak-322` on `sites-enabled/fanta.conf` drops the backup **inside** `sites-enabled`, which
  `nginx.conf` includes as `*` with no extension filter — a second server block for the same name.
  Write backups to `/etc/nginx/backups/`, which is included by nothing.
- Production's `passenger_ruby` lives in **two** files and both must move together:
  `/etc/nginx/conf.d/mod-http-passenger.conf:3` and `/etc/nginx/sites-enabled/fanta.conf:7`.

Outcome, measured under real traffic the same afternoon: 2533 requests, **zero 5xx, zero
exceptions**; aborted requests (`status=0`) fell from a ~1.2% baseline to 0.67%. Disk after the
cleanup and the build: 3.2 G free, with `shared/bundle` now holding three trees (`3.0.0`, `3.2.0`,
`3.4.0` — the first two are ~600 M of reclaimable leftovers once a rollback is off the table).

**Memory more than doubled, and Phase 8 must be sized on the new number.** Measured 2026-11-25,
after a full day and 137 k requests on one worker:

| | Ruby 3.2.2 | Ruby 3.4.13 |
|---|---|---|
| worker, fresh | ~105 M | **~235–250 M** |
| worker, settled | ~105 M | **~280–300 M** |
| pool ceiling of 6 | ~630 M | **~1.8 G** |

**This is a higher floor, not a leak** — the distinction matters and was checked deliberately. A
worker 20 minutes old that had served 29 requests already held 233 M, while one with 19.5 hours and
137 272 requests held 280 M: about +40 M over a day, which is an ordinary plateau. Had the fresh
worker started near 105 M and climbed, that would have been a leak and a blocker; it does not.

Irrelevant on this 15.8 G box, where four workers use ~1 G of 15 G and swap stays untouched. It
matters only for Phase 8: **size the replacement instance with ~1.8 G for the application**, and
ignore the ~630 M figure in the audit above, which predates the upgrade.

**Phase 6 — Node 20 → 24.** CI is already pinned to 24 (`.github/workflows/ci.yml`); the server is
the part that is left, and until it moves, CI builds the bundle on one Node and production builds
it on another. On the server this is a tarball swap into `/usr/local`, the same way the current one
got there — keep the old directory until a deploy has gone through, since a bad Node shows up as a
failed `yarn install` or a broken precompile, both mid-deploy. Three things worth doing at the same
time, because nothing currently records the intended version: add `engines.node` to `package.json`,
add a `.nvmrc`, and purge the apt `nodejs 12.22.9` so a PATH change can never expose it. Verify with
a real deploy, not just `node -v`: the risk is in webpack and the loaders, not the runtime. ~0.5 day.

**`engines.node` must land in the SAME change that moves the server, never before it.** Verified
2026-12-23: yarn classic only *warns* about a dependency's `engines`, but on the **root** package it
is a hard error — `error app@0.1.16: The engine "node" is incompatible with this module. Expected
version "^24". Got "20.10.0"` — and that is with no `engine-strict` set and no `.yarnrc` in the repo
at all. The Capfile requires `capistrano/yarn`, so every deploy runs `yarn install` on the server;
committing `engines` while the server is still on Node 20 fails every deploy from that moment.
`.nvmrc` is safe on its own — nothing in the deploy path reads it — and was added 2026-12-23
carrying `24`, matching the CI pin.

**Node 24 itself is verified, 2026-12-23**, on v24.24.0 from a tarball unpacked outside the system
so nothing on the machine changed:

- `yarn install --frozen-lockfile` — clean in 8.4 s, lockfile unchanged. Warnings are all
  pre-existing (two `resolutions` mismatches, chart.js declaring an invalid `pnpm` engine,
  react-on-rails wanting a `js-yaml` peer).
- **Production webpack build** — `webpack 5.106.2 compiled with 3 warnings in 23.5 s`, 83 files,
  79 manifest entries. All three warnings are the long-standing bundle-size ones.

Two static checks agreed beforehand: **`yarn.lock` has no `node-gyp` dependency at all** — no
node-sass, sharp, bcrypt or canvas, so there is no native ABI to rebuild — and of the 525 installed
packages declaring `engines.node`, **none excludes 24**.

The build ran through a copy of `config/shakapacker.yml` with `public_output_path: entry-n24probe`
and `SHAKAPACKER_CONFIG` pointing at it, because the dev server was up and a static build into
`public/entry` is the failure in CLAUDE.md that takes every React page down. The probe output was
deleted afterwards.

**Phase 7 — Disk, before Ubuntu.** 3.1 G free is not enough for an OS move and is uncomfortably
close for Phase 5. The cheapest fix by far is to grow the EBS volume to **40–60 G** — an online
operation (`modify-volume`, then `resize2fs`) that needs no downtime, and a 16 G root under a
`t3.xlarge` is undersized anyway. Pick the same size for the Phase 8 replacement, so the new box
starts with the headroom this one never had.

Failing that, reclaimable without consequence: the unused `ruby-3.0.1` under RVM, `apt-get clean`,
`shared/log` (186 M, and logrotate is already configured), and trimming `keep_releases`. The 2.1 G
swapfile can go too — it has not been touched once in 19 days of uptime (`SwapFree == SwapTotal`),
because the box uses 2.5 G of its 15.8 G. Leave it in place during an *in-place* upgrade if one is
ever attempted, but it does not need recreating on a new machine.

**Phase 8 — Ubuntu 22.04 → 24.04, by replacing the instance.** Build a fresh 24.04 box, install
RVM + the target Ruby + Node + nginx/Passenger, deploy to it, copy `shared/public` (125 M) and
`shared/config`, then move the Elastic IP across. The database is RDS and is not involved.

**Why 24.04 and not 26.04, decided 2026-12-26.** The console offers 26.04 LTS by default and it is
not disqualified: Phusion publishes a `resolute` suite (Passenger up to 6.3.1, the same ceiling as
`noble`), pgdg has `resolute-pgdg`, and NodeSource moved to a distro-independent `nodistro` suite
years ago. It was rejected on two counts. Phusion's `noble` module **pins the nginx ABI exactly**
(`nginx-common >= 1.24.0-2ubuntu7.1, << 1.24.1`) while the `resolute` package carries no version
bound at all — and a Passenger module that does not match its nginx is precisely what took
production down for six minutes on 2026-11-24. Second, the build inventory in
`docs_local/NEW_BOX_BUILD.md` was taken against 24.04; on 26.04 its glibc, OpenSSL and nginx package
names become guesses. 24.04 runs to 2029-04, which is far enough out that the extra two years 26.04
would buy do not pay for either risk. Launched from `ami-06425da233ee9182e` (Canonical, 2026-12-18).

**Size it the same — `t3.xlarge`, 4 vCPU, 16 G RAM — with a 40–60 G root instead of 16 G.** Only
the disk is short. Measured on 2026-11-01: 2.5 G of 15.8 G RAM in use, swap untouched across 19
days of uptime, and Passenger capped at a pool of 6 processes of roughly 105 M, so the application
could not exceed about 630 M however busy it got. **Superseded by the Ruby 3.4 figures in Phase 5 —
a worker is now ~280 M settled, so the ceiling is ~1.8 G.** CPU sits at 15–20% with a 15-minute load average
of 1.54 on four cores and no steal. Memory is over-provisioned roughly sixfold.

That makes 4 vCPU / 8 G — `c7i.xlarge`, say — the honestly right-sized shape, and it would cost
less. Resist it *here*: this phase already changes the OS, and Ruby and Node land around it, so
adding the instance type as a fourth variable means anything odd afterwards has four candidate
causes. Keep the machine identical, move the OS, then right-size later as its own change with
measurements from the new box. Do not cut the cores in either case — deploys run `yarn install`
and `assets:precompile` on the server, and webpack will take whatever CPU and memory it is given.

This is recommended over `do-release-upgrade` for three reasons: a 16 G root with 3.1 G free is a
bad place to attempt an in-place release upgrade, since running out of space halfway leaves a
system that is neither version; rollback becomes moving an IP back rather than restoring a
snapshot; and the new box can be smoke-tested at leisure while the old one keeps serving. What
makes it cheap is that the box holds almost no state — 125 M of uploads, and everything else is
either in RDS or rebuilt by a deploy.

Things that must be rebuilt rather than copied, because 24.04 moves glibc and OpenSSL (3.0.2 →
3.0.13): every RVM Ruby, every native gem (`pg`, `nokogiri`, and `sassc` if it is still around),
and Passenger. Note also that nginx jumps 1.18 → 1.24 and the Passenger module must be built
against the new nginx. Afterwards, re-point CI at the new image: `runs-on: ubuntu-24.04` in
`.github/workflows/ci.yml`, which is deliberately pinned to `ubuntu-22.04` today precisely so that
it matches this server. ~1 day plus a cutover window.

26.04 is skipped on purpose: Ubuntu does not offer a direct 22.04 → 26.04 path, and 24.04 is
supported to 2029-04, which is past the point where this plan will have been run again.

### The deadline, and the net under it

**22.04 standard security maintenance ends 2027-05-31** — five months from 2026-12-22. ESM through
Ubuntu Pro then runs to May 2032, so missing the date does not leave the box unpatched; it changes
how patches arrive, not whether.

Register Pro on the **current** box before starting, not after something slips. Two caveats worth
settling first rather than discovering in May: Canonical's free personal tier is written for *five
physical machines* and an EC2 instance is a VM, and AWS also sells Ubuntu Pro AMIs billed per hour,
which is a different thing with a different price. Establish which of the two applies here while
there is no pressure.

### When to cut over — measured 2026-12-23

Only the **cutover** needs a quiet window. Building and smoke-testing the new box needs none at all,
and the cutover itself is about half an hour: stop cron on the old box, move the IP, verify.

Deadlines live on `tournament_rounds`, **not** on `tours` — `tours.deadline` is nil for all 7,770
rows of the active leagues, so a query against it silently returns nothing and looks like a quiet
calendar. Read `TournamentRound#deadline` and the unfinished `tournament_matches`.

Windows with no deadline and no unplayed match, next three weeks:

| window | length |
|---|---|
| Dec 23 19:21 → **Dec 26 11:00** | 64 h |
| Dec 27 19:00 → Dec 29 16:30 | 46 h |
| Dec 30 20:00 → Jan 1 11:00 | 39 h |
| **Jan 6 20:00 → Jan 8 17:30** | 46 h |
| **Jan 10 17:30 → Jan 12 16:00** | 46 h |
| Jan 12 19:30 → Jan 15 15:30 | 68 h |

**"Only 30% of the leagues are playing" is true and misleading.** The 223 active leagues split
england 57, ukraine 53, italy 25, spain 21, germany 18, france 10, then britain, turkey, england_3,
portugal, netherlands, belgium in single digits. What is quiet is italy, spain, germany, france,
turkey and ukraine — all on winter break, ukraine with 264 postponed tours. What is playing is
**england plus britain, england_3, belgium and portugal — 78 leagues, 35%, and the largest single
block of users** — and they are playing *more* often than usual: rounds on Dec 26, Dec 29 and Jan 1.
The holiday fixture list is the opposite of a quiet period for them.

**The blocker is not the calendar, it is Node.** Nobody has run `yarn install` under Node 24 against
this dependency set — CI is pinned to 24 but has not run since being pinned. That is the one unknown
that can consume a window, and it can be settled at any time, off the critical path, for free.

So: **do not aim at the 64-hour window that starts now.** It is the longest one available, and it is
Christmas Eve, with nothing prepared and the OS deadline five months out. Use the holiday to verify
Node 24 and build the box at leisure; aim the cutover at **Jan 6-8 or Jan 10-12**, by which point the
new instance has been serving smoke tests for a week. Jan 12-15 is longer still if more rehearsal is
wanted.

**What was actually decided (2026-12-26): Dec 29, 18:30 UTC.** The box was built on Dec 26 rather
than in January, which collapsed the argument above — the reason to wait was that nothing was
prepared, and three days later everything was. The chosen moment sits just past the end of the
Dec 27 → Dec 29 16:30 window in the table, so it is NOT a deadline-free slot: the english block
plays on Dec 29. That is tolerable only because an EIP reassociation is seconds of downtime and
reverses in seconds, which a rebuild never did.

### Cutover runbook

Build and verify at leisure; the window itself is short. Order matters in exactly one place.

#### On the day — agreed 2026-12-29, 18:30 UTC (20:30 Kyiv)

Both boxes are built and deployed. The identifiers, so none of this has to be looked up under time
pressure:

| | old (live) | new |
|---|---|---|
| instance | `i-04360977672de3a62`, eu-west-1b | `i-0600eefccae5fa025`, eu-west-1a |
| address | `46.137.168.55` (EIP `eipalloc-044ee88a085e3e0c2`) | `18.201.116.215` |
| private / Loki `host` | `ip-172-31-39-196` | `ip-172-31-19-133` |
| code, 12-29 17:00 | `bc8b87c` (Release 5.7.0) | `bc8b87c` — the same |
| crontab | 16 entries, live | 0 entries |
| disk | 16 G | 46 G, 39 G free |
| ruby / node | 3.4.13, node 20 | 3.4.13 with YJIT, node 24.24.0 |

**Pre-flight, changing nothing.** `/` and `/players` answer 200 by IP with a `Host:` header;
`crontab -l` on the new box says *no crontab*; `REVISION` matches the live box; nginx listens on
`:443` and the mapped passenger module has no `(deleted)` marker. For YJIT ask
`ruby -e 'p RubyVM::YJIT.respond_to?(:enabled?)'` — a bare `RubyVM::YJIT.enabled?` on a plain
`ruby` answers "not running in this process" and reads exactly like a box built without it, which
is how this box was misreported on 12-29.

Audited the same afternoon on the new box: `shared/public` 130 M, `master.key` and
`application.yml` in `shared/config`, `HC_PING_KEY` in `~/.profile`, Alloy active with its token
file, the `cloud-init-hold` apt pin, a Let's Encrypt certificate for `mantrafootball.org`,
`passenger_ruby` at the 3.4.13 wrapper in **both** nginx files, the four Passenger packages held,
and no `(deleted)` marker. Still unproven, and worth doing in the window: that Alloy's lines are
arriving in Loki (prove it with a marked request, not by eyeballing recency) and that Rollbar
reports from the new box.

**Then, in this order and no other** — revised on the afternoon of 12-29, once both boxes were
already serving `bc8b87c`:

1. **Wait for the lineups, not for the clock.** `Tour.locked.where(lineups_generated: false).count`
   must be **0**. A deadline is followed by up to ~11 minutes of cron work — `tours:lock_deadline`
   on `0,5,10…` locks the tours, then `tours:generate_lineups` on `1,6,11…` clones a lineup for
   every manager who set none — and pulling cron in the middle of it leaves those managers with no
   lineup for a round that is already locked. Tonight that is live: england's deadline is 18:00 UTC
   (57 tours), england_3's is 18:15 (5), so the last expected generation is **18:26**, four minutes
   before the switch. An earlier draft of this section asked for deadlines to be kept out of
   18:00–19:30 UTC; they are not, so the count is the gate.
2. **`crontab -r` on the OLD box, `46.137.168.55`.** First, always. Both boxes share one RDS and
   `auction_rounds:process` is not idempotent, so two crontabs at once corrupts data rather than
   causing downtime — the one failure here that is not reversible. On 2026-12-26 a deploy to the new
   box left 16 jobs live against production for nine minutes; the damage audit came back clean, but
   that was luck, not a margin. Keep a copy first: `crontab -l > /tmp/crontab.bak`, since `crontab -r`
   neither asks nor leaves one.
3. **Check nothing is still running** before handing the crontab over:
   `pgrep -af 'rake tours:|rake auction_rounds:'`. Removing the crontab does not kill a task already
   in flight, and the lock files that keep tasks from overlapping are per-box.
4. **Install the crontab on the new box** — `cd /var/www/fanta/current && bundle exec whenever
   --update-crontab fanta --set environment=production`, which takes seconds. A deploy does the same
   thing and takes two minutes; it is no longer needed for anything else, because the new box is
   already on the same revision as the live one.
5. **Reassociate the EIP** from the old instance to `i-0600eefccae5fa025`. The `fanta-ops` IAM user
   has neither `AllocateAddress` nor `AssociateAddress` — verified 2026-12-26 and again 12-29 by dry
   run — so this step is the **user's**, in the EC2 console under Network & Security → Elastic IPs →
   Actions → Associate, with *Allow this Elastic IP address to be reassociated* ticked. Two things
   happen in that instant: the new box loses `18.201.116.215`, and the old box is given a **new**
   auto-assigned address (its subnet has auto-assign on), so it is no longer reachable at the one
   you have been using. Look its new address up before you need it.
6. **Confirm the domain serves the new box**, and **prove exactly one crontab exists**: 16 jobs on
   the new box, none on the old.

**Why cron moves before the address, which reverses steps 2-5 of the older draft.** The crontab has
nothing to do with the IP — the tasks talk to RDS directly — so doing the handover back to back
shrinks the gap from however long the console step takes to a few seconds, and "exactly one machine
holds the crontab" still holds at every instant. The 2-minute job is `auction_rounds:process`, and
that is the one worth shortening a gap for. **`tours:live_inject` is every 15 minutes**, not every
two — FotMob serves its page with `max-age=600`, so a shorter step is answered with the copy the
previous poll created — which means live scoring tolerates a gap of minutes without noticing. Said
otherwise on the night and corrected here: a live match was the reason given for hurrying, and it
was not one. No data is lost either way — a `live` match is driven to `finished` by continued
polling regardless of kickoff.

**Afterwards.** Stop the old instance, do not terminate it — it is the rollback for a week. Leave
its Alloy running for the same reason, and read dashboards with `host="ip-172-31-19-133"` pinned
until it is switched off for good (backlog item 17).

**Rollback.** Reassociate the EIP back, and move the crontab back with it, under the same
one-machine rule. The old box is untouched and running throughout; nothing in this sequence writes
to it except `crontab -r`, and `/tmp/crontab.bak` is the copy of what that removed.

1. **The Elastic IP is already in place — done 2026-12-24.** Production runs on
   **`46.137.168.55`**, an address the account owns (`Association.IpOwnerId` is the account id, not
   `amazon`). Until that day the account held no Elastic IPs at all and both instances carried
   Amazon-assigned addresses, so an earlier draft of this runbook told you to "move the Elastic IP
   across" when there was none to move.

   **The cutover is therefore an EIP reassociation, not a DNS change.** Point the address at the new
   instance and traffic follows in seconds; rollback is pointing it back. Nothing waits on TTL and
   nothing depends on a resolver somewhere honouring it.

   Doing it ahead of time also removed a **standing availability risk**: an auto-assigned address
   survives a reboot but **not a stop/start**, and AWS schedules host-retirement events that require
   exactly that. Production would have come back on a different address with DNS still pointing at
   the old one.

   What it cost, and the lesson in it: associating the EIP **changes the instance's public address
   immediately**, and the old one is released at once. The site is down from that moment until the
   A record is updated — on 2026-12-24 that was about a minute, with Cloudflare's resolver the last
   to let go of the stale entry while Google and Quad9 had already moved. Lower the TTL to 60 and
   let the old one expire *before* associating, and do the Route 53 edit in the same sitting.
   `PRODUCTION_SERVER` in `config/application.yml` also has to be updated, or the next deploy opens
   an SSH connection to a released address: `Capfile` loads that file into `ENV` and
   `config/deploy/production.rb` reads the host from it.

   Still to do here: lower the TTL again before the January cutover (it is at 60 now and can stay).
   Checked 2026-12-29 16:55 UTC: the EIP `46.137.168.55` is still associated with the old instance
   `i-04360977672de3a62`, as it should be until the switch.

   **An earlier draft also asked for an EBS snapshot here. It has moved to step 7, where it is
   worth something.** Nothing in the cutover touches the old box: the rollback is pointing the
   address back, and the machine it points at is untouched and running. A snapshot protects against
   the step that destroys the volume, which is the termination a week later, not this.

   **And one thing this step does NOT need: editing `PRODUCTION_SERVER`.** The address does not
   change when it is reassociated — `46.137.168.55` simply starts pointing at the new box, so the
   next `cap production deploy` lands there with no edit at all, and `SKIP_CRON` stops being needed
   in the same moment. The warning above about updating it belongs to the 2026-12-24 attachment,
   when the instance's *public address* changed under it. `docs_local/NEW_BOX_BUILD.md` repeats that
   warning for the box's own copy of `application.yml`; the server copy does not carry the key at
   all — it holds `SECRET_KEY_BASE` and the mail and Telegram secrets, while the deploy hosts live
   only in the working copy.
2. **Build the new box** alongside the old one, same `t3.xlarge`, 48 G gp3, and — this is not a
   detail — in **`eu-west-1a`, NOT the `eu-west-1b` the current box sits in.** Both RDS instances
   live in `eu-west-1a`, so today every row the application reads crosses an availability zone and
   is billed: `EU-DataTransfer-Regional-Bytes` was **$38.34 in November** and is growing ($29.16 in
   September, $35.95 in October). CloudWatch confirms the source — `mantra-production` transmits
   **126-157 GB/day**, ~3.9 TB/month, which at $0.01/GB is exactly that line. Launching the
   replacement in `1a` takes it to zero. **≈$460/year for picking a different letter in a dropdown**,
   and it is free only while the box is being replaced anyway.
   RVM + Ruby 3.4.13, Node 24, nginx + Passenger from the Phusion repo using the `signed-by`
   keyring layout, then `apt-mark hold` the four Passenger packages.

   **YJIT: decided 2026-12-24 — build the new Ruby WITH it.** Rust is needed at build time:

   ```
   curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
   rvm install ruby-3.4.13 --enable-yjit --disable-binary
   ruby -e 'p RubyVM::YJIT.respond_to?(:enabled?)'   # true = compiled in
   ```

   **`ruby -v` cannot answer this and must not be used for it.** The banner lists what is enabled in
   that process, so a correct YJIT build still prints `+PRISM` alone, and a bare
   `RubyVM::YJIT.enabled?` says "not running here", not "not built". Both report a good box as a
   broken one — which is how the new instance was misread on 2026-12-29, three days after it was
   built with YJIT. `ruby --yjit -e 'p RubyVM::YJIT.enabled?'` tests activation;
   `rustc --version` corroborates the build. Details in *Runtimes* in `docs_local/NEW_BOX_BUILD.md`.

   Only the new instance. The current box is retired within days, so rebuilding its Ruby would risk
   a live machine for nothing.

   The reasoning, and its limits. MONITORING.md §7 measures **three quarters of the time on the
   heaviest pages as Ruby and rendering** (match page: db 95 ms of 442; team page: 133 of 582),
   which is exactly what a JIT speeds up and exactly what the query work could not touch. Memory is
   the cost — Shopify measured YJIT on Ruby 3.3 at **+21% on average** on Linux x86-64, reduced
   again in 3.4, with `--yjit-mem-size` available to cap it. Against this box that is noise: 1.3 G
   in use of 15 G, a Passenger pool ceiling near 1.8 G, so +21% is roughly +380 M.

   **Building with support is not the same as switching it on, and this is the part that makes the
   decision cheap.** `load_defaults 8.1` sets `yjit = !Rails.env.local?`, so it will come on by
   itself — but `config.yjit = false` turns it off again with a deploy, no rebuild. Treat the
   published benchmark numbers as synthetic and measure instead: the daily p95 for the four
   endpoints over Dec 16-22 is in MONITORING.md §7 and is the before-figure.
3. **Carry the state.** It is small: `shared/public` (129 M of uploads) is the only irreplaceable
   thing, plus `config/master.key` and `config/application.yml`, `HC_PING_KEY` from `~/.profile`,
   `/etc/default/alloy` (the Grafana token), `/etc/apt/preferences.d/cloud-init-hold`, and the
   certbot certificates or a fresh issue. The database is RDS and is not touched.
   `node_modules` (1.1 G), `shared/bundle` (295 M), releases and logs are all rebuilt by a deploy.
4. **Set `passenger_ruby` in BOTH files** — `/etc/nginx/conf.d/mod-http-passenger.conf` and
   `/etc/nginx/sites-enabled/fanta.conf`. Getting this wrong on 2026-11-24 cost 197 HTTP 500s over
   six minutes, and nothing in the deploy fails when it happens.
5. **Deploy and smoke-test by IP**, before any DNS or IP move: the four endpoints from MONITORING.md,
   a React page, a lineup, an auction. Confirm uploads render, Alloy ships to Loki, and
   `grep passenger /proc/$(cat /run/nginx.pid)/maps` has no `(deleted)` marker. Do **not** put
   "Rollbar reports" on this list — the account is deactivated and answers every report with
   `429 "This account has been deactivated"` (MONITORING.md), so it cannot be verified on either
   box. Loki is the only error channel the cutover has.
6. **Stop cron on the old box FIRST.** This is the one ordering that can corrupt data rather than
   cause downtime. Both boxes point at the same RDS, and `auction_rounds:process` is **not
   idempotent** — `AuctionRounds::Creator` run twice builds a duplicate next round. The same is true
   of anything that creates rather than updates. Exactly one machine may hold the crontab at any
   moment: `crontab -r` on the old box, then move the IP, then `whenever --update-crontab` on the new
   one (a deploy does this). Healthchecks will flag the gap; that is correct and expected.

   **Do not open the window until every locked tour has its lineups.** A team that set no lineup
   gets the previous one cloned by `Tours::LineupGenerator`, driven by `rake tours:generate_lineups`
   — and that task takes only tours that are ALREADY `locked`, so the two crons run in sequence:
   `tours:lock_deadline` on `0,5,10…`, then `tours:generate_lineups` on `1,6,11…`. A deadline is
   therefore followed by up to ~11 minutes of work that must not be interrupted, and the honest
   gate is a number, not the clock:

   ```ruby
   Tour.locked.where(lineups_generated: false).count   # must be 0 before crontab -r
   ```

   On 2026-12-29 this mattered: the cutover was set for 18:30 UTC with england deadlines at 18:00
   (57 tours) and england_3 at 18:15 (5), which put the last expected generation at 18:26 — four
   minutes of slack. Pulling cron early would have left 62 managers without a lineup for a round
   that was already locked, which no later run repairs on its own.

   **And `crontab -r` does not kill what is already running.** A `generate_lineups` or `live_inject`
   in flight on the old box keeps going, and the lock files that keep those tasks from overlapping
   are per-box — so installing the crontab on the new box while the old one is still mid-task can
   run the same task twice, which is the exact failure this step exists to prevent. Check before
   handing over:

   ```bash
   ssh <old box> 'pgrep -af "rake tours:|rake auction_rounds:" || echo clear'
   ```

   **One deliberate departure from the order above.** The crontab has nothing to do with the
   address — the tasks talk to RDS directly — so `crontab -r` on the old box, the `pgrep` check,
   and `whenever --update-crontab` on the new one can be done back to back, with the EIP moved
   afterwards. "Exactly one machine holds the crontab" still holds at every instant, and the gap
   shrinks from however long the console step takes to a few seconds. That matters whenever a match
   is live: `tours:live_inject` runs every two minutes, and a long gap is a frozen scoreline on the
   site.
7. **Leave Alloy running on the old box, and read dashboards with `host` pinned.** Both boxes
   ship under identical labels, so until one is switched off every ungrouped panel sums them and
   reads as doubled traffic. Switching Alloy off at the cutover would be the wrong fix: the old box
   is the rollback, and a rollback with no logs is not one. Pin
   `host="ip-172-31-19-133"` in queries for the week instead, and see backlog item 17 for the
   shutdown once the instance is stopped for good.
8. **After** — keep the old instance **stopped, not terminated**, for a week. A stopped instance
   costs only its EBS (~$1.5/month for 16 G), which is the cheapest insurance available.

   **Snapshot the root volume BEFORE terminating, and only then terminate.** The volume is
   `vol-092365f89a50ef15d` (`/dev/sda1` on `i-04360977672de3a62`, 16 G, attached since 2023-08-09),
   and termination takes it with it — the snapshot is the only thing that outlives the instance, and
   the only answer left if something nobody migrated turns out to have lived on that disk. As of
   2026-12-29 the account holds exactly one snapshot, `snap-0d745d7f465b5d000`, taken 2026-11-30
   before an apt upgrade: a month old, and older than the Ruby 3.4.13 move and every release since.
   Do not count it as this one.

   **It has to be done in the console.** `fanta-ops` is not authorised for `ec2:CreateSnapshot` — a
   dry run on 2026-12-29 answered `UnauthorizedOperation`, no identity-based policy allows the
   action — so no session can take it, and neither can the box itself: there is no IAM instance
   role and no registered SSM.

   Drop the snapshot a month after terminating. Re-point CI: `runs-on: ubuntu-24.04` in
   `.github/workflows/ci.yml`, pinned to 22.04 today precisely to match this server.

**Phase 7 folds into this.** Growing the current 16 G volume to 40–60 G was the plan when the
replacement was far off; with five months left it is work and money spent on a box that is about to
be thrown away. The replacement starts at 48 G instead. Do Phase 7 separately **only** if the disk
becomes a problem before the migration — 3.9 G free as of 2026-12-22, and a deploy needs roughly a
gigabyte of it.

### Cost

**It does not rise in any way worth noticing.** `t3.xlarge` in `eu-west-1` is ~$0.1824/hour,
≈ $133/month, and the replacement is the same shape, so the compute line does not move.

| | delta |
|---|---|
| same `t3.xlarge` | $0 |
| root volume 16 G → 48 G (gp3) | **≈ +$3/month** |
| both boxes up during build and test (~3 days) | ≈ $13, one-off |
| old box stopped for a week afterwards | ≈ $0.4, one-off |

**The lever that actually matters is unrelated to this work.** A 1-year no-upfront Compute Savings
Plan takes that $0.1824 to roughly $0.1149 — **$133 → $84/month, about $590 a year** — with no
technical risk and no coupling to the instance's OS or type.

**Checked 2026-12-23: the account holds no Savings Plans at all** (Billing → Savings Plans →
Inventory, "No Savings Plans"), and no reserved capacity, so every compute hour is billed
on-demand. That saving is sitting there unclaimed and is worth more than every optimisation in the
backlog put together. Buy it **before** the migration, not after — a Compute Savings Plan commits to
dollars per hour, not to an instance, so replacing the box does not disturb it.

Size the commitment to **production alone**. Staging is a separate instance and was stopped when
this was checked, so committing for it would buy hours nobody uses: unused commitment is simply
lost. One `t3.xlarge` running 24/7 is roughly $0.11/hour at plan rates. A 3-year term goes to about
$0.1056 — another ~$8/month — which is real but small against locking a hobby-scale project in for
three years. Savings Plans do **not** cover RDS; that needs its own Reserved Instance.

**RDS is the smaller line.** The whole bill, read from Cost Explorer on 2026-12-23, is
**$286.02 for November** and has been steady since June: EC2-Instances $145.34, Tax $47.67, RDS
$43.44, **EC2-Other $42.01**, then VPC $4.60, S3 $2.16 and small change. RDS is two instances — a
`db.t4g.small` for production (~$25.5) and a `db.t4g.micro` for staging (~$12) — plus ~$5.5 of
storage and ~$1 of backups. Production runs PostgreSQL 18.3 on aarch64 (Graviton) and the database
is 1404 MB.

Two things follow that this plan did not account for. **Tax is ~20% on everything, so every saving
is a fifth bigger than its sticker.** And **`EC2-Other` is almost entirely cross-AZ traffic to the
database** — $38.34 of its $42.01, growing month on month, because the instances are in
`eu-west-1b` and both databases are in `eu-west-1a`. That is fixed for free by launching the
replacement in `1a`, which is why the runbook now says so in bold. The rest of `EC2-Other` is
$3.52 of gp2 volumes and a cent of snapshots — nothing to find there.

Full breakdown, and the least-privilege IAM policy for reading this directly instead of from
screenshots, are in `docs_local/AWS_COSTS.md`.

**Do not right-size during this phase**, and in particular do not cut cores. The audit already
argues this — four variables changing at once leaves four candidate causes for anything odd — and
MONITORING.md §7 adds a second reason: the team page's p95 triples under its *own* concurrency,
which is CPU-bound view rendering, so fewer vCPUs would make the worst page worse. Deploys also run
`yarn install` and `assets:precompile` on the server and webpack takes whatever it is given.
Memory is genuinely over-provisioned — 1.3 G of 15 G in use on 2026-12-22, against a ~1.8 G pool
ceiling — but **right-sizing turns out to save nothing, and the audit above is wrong about this.**
Checked 2026-12-23 against eu-west-1 on-demand: `c7i.xlarge` (4 vCPU, 8 G) is **$0.1915/hour against
`t3.xlarge`'s $0.1824** — 5% *more* for half the memory. `t3` is burstable, and this box sits at
15-20% CPU, comfortably inside the 40%-per-vCPU baseline it already pays for, so the spare 16 G is
effectively free. The only shape that would actually cut the bill is `t3.large` at ~$67/month, and
that halves the cores — which MONITORING.md §7 says is the wrong direction, because the team page's
p95 triples under its own CPU-bound rendering. **Keep `t3.xlarge`. It is already the economical
shape for this load profile; the saving is in a Savings Plan, not in the instance type.**

**Phase 9 — Opportunistic, after the deadline work.** `react_on_rails 13.4 → 17` (four majors; needs
`ruby >= 3.3`, so Phase 4 unblocks it, and it releases the `connection_pool` pin), `shakapacker
7.1 → 10`, `sprockets 3.7.2 → 4.4.1` (manifest already in place) which in turn frees Rack 3,
`puma 6 → 8`, `devise 4.9 → 5`, `bootstrap 4.3.1 → 5.3`, `chartkick 3.4 → 5`, yarn classic → berry.
Each on its own PR. Drop `webdrivers` outright — the gem is deprecated in favour of Selenium
Manager, which is built into `selenium-webdriver`.

## Effort

| phase | | estimated | actual |
|---|---|---|---|
| 1 | Rails 8.1 | ~1–2 d | ✅ done (defaults 0–1 only; 2–4 still open) |
| 2 | Ruby 3.4 dry run | ~0.5 d | ✅ done 2026-11-20, 5 blockers, all small |
| 3 | Fix what it found | ~0.5–1 d | ✅ folded into phase 2 — sassc builds, so it was minutes |
| 4 | Flip the pins | ~0.5 d | ✅ done — **seven** sites, not five |
| 5 | Ruby on the servers | ~0.5 d + watching | ✅ staging 11-23, production 11-24, **12-min outage** |
| 6 | Node 24 on the servers | ~0.5 d | ✅ on the new box (v24.24.0); the old one stays on 20 and is retired |
| 7 | Disk | ~1 h (grow the volume to 40–60 G) | deferred; 3.2 G free after the cleanup |
| 8 | Ubuntu 24.04 cutover | ~1 d + a window | box built 12-26, deployed and smoke-tested 12-29; only the switch itself is left |
| 9 | Gem catch-up | open-ended, separate | not started |

Ship as separate PRs — Rails, then Ruby, then Node — so that if something surfaces in production it
is obvious which of them caused it. The OS move is not a PR at all; it is an infrastructure change
with its own rollback.

## What is left, in the order to do it

1. **Node 20 → 24 (phase 6).** The last end-of-life runtime, out of support since 2026-04-30. Same
   untested shape Ruby had — CI is already on 24, the servers are not, and nobody has run
   `yarn install` under 24 against this dependency set. Safer than Ruby was, though: a tarball swap
   in `/usr/local` that can be verified *before* any deploy, with no equivalent of the
   deploy/`passenger_ruby` window that cost 197 HTTP 500s on 2026-11-24.
2. **Phases 7 and 8** — disk, then the OS by replacing the instance. Size the new box with the
   *new* memory figures (see phase 5), not the ones in the audit above. Note the disk is no longer
   as tight as the audit says: 4.0 G free since the stale bundles went.
   **Replacing the instance is also when YJIT stops being hypothetical** — see the defaults entry
   below.
3. **Staging leftovers.** The stale `newrelic_agent.log` is still there; the gem is long gone.

## Done

- **Ruby 3.4.13 and Rails 8.1.4**, production 2026-11-24, released through `staging` into `master`
  (`ruby '3.4.13'`, `.ruby-version` 3.4.13 are on master). The deploy/`passenger_ruby` lesson from
  that day is in CLAUDE.md and is the reason phase 6 is ordered the way it is.
- **Passenger 6.0.18 → 6.2.2**, 2026-11-28. Verified live rather than by `passenger-status`: the
  apt packages read 6.2.2 and the running nginx master maps `passenger_module.so` with no
  `(deleted)` marker, which is the only honest proof the new module is the one in memory.
- **Rails 8.1 framework defaults**, merged 2026-12-13, **live on production 2026-12-14**.
  `load_defaults 8.1` is set and `new_framework_defaults_8_1.rb` is gone. All six defaults were
  verified active from a booted environment rather than read off the diff. Checked before flipping:
  no controller does a relative `redirect_to`, no view puts JSON into a script context, and the
  finder-order guard only bites models with no primary key.
  The switch also sets `yjit = !Rails.env.local?`, which the generated checklist does not mention.
  Production now measures `config.yjit=true` with `RubyVM::YJIT defined=false` — a true no-op,
  because that Ruby is built without YJIT. It stops being a no-op the moment the Ruby is rebuilt,
  which replacing the instance in phase 8 would do. See CLAUDE.md.
- **Bundle housekeeping**, 2026-12-13: `shared/bundle/ruby/3.0.0` and `3.2.0` dropped, 886 M, which
  took production from 3.1 G free to 4.0 G. Nothing referenced them — every release carries
  `BUNDLE_PATH: shared/bundle` and Bundler picks the subdirectory by the running Ruby's ABI, so a
  rollback to any kept release still resolves to `3.4.0`.
  **`ruby-3.2.2` itself stays, deliberately, as insurance — do not remove it without asking.** It
  is what makes the one remaining rollback shape possible: reverting a release *together with*
  `passenger_ruby`. That path also needs a `bundle install` under 3.2 now that its bundle is gone.
