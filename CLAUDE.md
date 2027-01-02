# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

MantraFootball ("fanta") — a fantasy football app. Ruby on Rails (Rails 8, Ruby 3.2) with a
React front-end (react_on_rails + shakapacker), PostgreSQL. Tests: RSpec. Linting: RuboCop.

## Backlog

The feature backlog lives in [docs/BACKLOG.md](docs/BACKLOG.md) — read it for planned work and
priorities. Keep only planned/unfinished items: when a feature is finished, DELETE it from the
file (do not keep a "done" section).

## Reminders

`docs_local/REMINDERS.md` holds scheduled work — cutover dates, things to do once something else
has settled. Read it when you start, and if an item is due or overdue, say so.

**Then ask.** An item there is a note the user left themselves, not an instruction to you: never
start one because it is written down, however routine it looks, and least of all when it touches
production. A `SessionStart` hook pastes the file in for the main session; a subagent gets this
file instead, which is why the rule is written here as well.

The file is in `docs_local/`, so a fresh clone will not have it. Its absence is normal and means
nothing is scheduled — do not go looking for it elsewhere or recreate it from memory.

## Conventions

Whenever you discover a non-obvious project rule, gotcha, or preferred pattern while working,
append it to this list so future sessions don't rediscover it. Keep entries short and specific.

- NEVER run `git commit` or `git push` — the user commits and pushes themselves.
- Commit messages are a SUBJECT LINE ONLY — no body, no bullet list, no trailer. Imperative,
  short, sentence case, as the existing history reads. The reasoning belongs in the code as a
  comment, or in `docs/`, where it is read; nobody goes looking for it in `git log`.
  - Comments are written in ENGLISH everywhere, never Ukrainian — in app code, specs, front-end,
    scripts and config alike. In Ruby application code avoid comments altogether: name the method so
    the code reads without them, and put reasoning that genuinely needs prose in `docs/` or in the
    spec. Specs and front-end files may carry comments, still in English.
- Working notes go in `docs_local/`, which is gitignored: lists being worked through, one-off
  findings, anything true only until it is dealt with. `docs/` is for what the project keeps.
  A fresh clone has no `docs_local/`, so nothing may depend on a file being there.
- Match the check to what CHANGED, not to the fact that something changed. Ruby or specs →
  full rspec + full RuboCop. Client code → `npx tsc --noEmit` + eslint on the touched paths.
  HAML, locales, comments or `bin/*` → only the linter that covers them, if any: no spec touches
  a layout partial (`spec/views` holds `standings` and `tournaments` and nothing else), so a
  4-minute suite run after an emoji swap buys nothing. Run the full suite ONCE before handing
  the work over to be committed, not after every edit of a batch. Whatever ran must be green.
- i18n: edit `config/locales/{en,ua}.yml`, then run `bundle exec i18n export` to regenerate
  `app/client/locales/locales.json` (it is generated — do not edit it by hand).
- Bootstrap 4 in manage/legacy views: use `mr-*`/`ml-*` (not `me-*`/`ms-*`), no `gap-*` utility.
- Resolve a club by its Transfermarkt id via `Club.for_tm_id(tm_id)` (do NOT name such helpers
  `find_by_*` — RuboCop's Rails/DynamicFindBy rewrites the calls to `find_by`).
- Transfermarkt deletes transfer rows it later considers wrong (e.g. a "Without Club" contract-expiry
  entry once the player re-signs), so `ClubTransfers::HistoryImporter` must prune stored tm-sourced
  transfers TM no longer lists — a leftover row stays the newest one and silently blocks all further
  `ClubTransferRequest`s for that player.
- Champion titles are a MANTRA-only thing: `results.title` and the `UserTitle` row behind it are
  written by `Manage::LeaguesController#assign_title`, an admin button, and are never awarded in a
  fanta league (`tournaments.mode`). A fanta league still has a winner at `results.position = 1` —
  he just gets no title, no `champion_number`, and no place in `Managers::Leaderboard`, which ranks
  on `UserTitle` rows. An archived fanta league with `title = false` everywhere is correct, not a
  button somebody forgot to press.
- Two ways a query sneaks back in after you thought you had cached it, both found on 2026-12-20
  and both silent. `@x ||= something.exists?` NEVER caches a false, so a predicate whose answer is
  normally `false` re-queries on every call — `Tour#national?` cost 93 identical queries on one
  match page; memoise with `defined?`. And `.size` on an UNLOADED relation is a `COUNT(*)` every
  time, so a memoised relation read three times is three counts — `.load` it if the records are
  going to be read anyway, which also keeps it a Relation for callers that spawn their own `where`.
- `.includes` on an ASSOCIATION throws away a preload: `current_user.teams.includes(league: :x)`
  spawns a fresh relation off the association and goes back to the database, so everything
  `ApplicationController#preload_nav_teams` loaded is discarded. Filter and walk a preloaded
  association in memory instead (`teams.select { ... }`, as `_mob_header` does). The nav is in
  the chrome of every page, so getting this wrong is paid for everywhere at once.
- A team is reused across seasons, so it has MANY joins (`Team has_many :joins`). Never look up
  "the" join by team — scope by season (`Join.current_season`) or go through the auction bid
  (`AuctionBid#join`). Same for admin lists: `Join.pending` alone leaks past-season leftovers.
- Creating `ClubTransferRequest`s by hand (TM down / move not on TM yet): follow
  [docs/MANUAL_CLUB_TRANSFERS.md](docs/MANUAL_CLUB_TRANSFERS.md) — console helper, lookup snippets and
  the gotchas (leave `tm_transfer_id` nil; confirm in the UI, never by flipping `status`).
- When TM blocks the SERVER's IP (CloudFront `HTTP 405` from EC2) but not yours, don't fall back to
  hand-made requests: run the import locally, copy `tmp/transfermarkt_cache` into the prod release and
  re-run it there — `TransferHistoryParser` then reads the cache and never calls TM. `TM_SKIP_CACHE`
  must NOT be set on the prod side (it disables the cache read), and the cache is stale after 7 days.
  See [docs/MANUAL_CLUB_TRANSFERS.md](docs/MANUAL_CLUB_TRANSFERS.md).
- TM's JSON API (`tmapi-alpha.transfermarkt.technology`) is being decommissioned and breaks in new
  ways (dead DNS, refused TLS handshake). `ApiParser`/`ClubSquadParser` therefore fall back to
  `PlayerHtmlParser`/`ClubSquadHtmlParser`, which scrape `www.transfermarkt.com` — the host the
  working `ceapi/*` endpoints already use. `RetriableApi` fails fast (no 10/20/30s sleeps) on DNS
  and TLS-alert errors so the fallback kicks in immediately.
- Player `name` is the SURNAME only (`first_name` holds the given name) and accents are stripped
  (`Núñez` → `Nunez`), so search players by ASCII surname and disambiguate on `first_name`/`birth_date`.
- An `AuctionRound` stays `active` until the cron job (`auction_rounds:process`, every 2 min) picks it
  up, so the *deadline* — not the status — is what closes it for bidders: gate writes on
  `AuctionRound#editable?`, never on `active?`. The same cron overlap is why `AuctionRounds::Manager`
  takes `round.lock!` + re-checks `active?` inside its transaction: `process_auction` →
  `AuctionRounds::Creator` is NOT idempotent and a second pass builds a duplicate next round.
- Over-budget bids are trimmed (biggest bid first, down to `player.stats_price`, cascading to the next
  one) ONLY in the first stage of the primary auction; every other round drops such a bid whole.
- `Results::Updater`/`FantaUpdater` write results through *separate* queries (`by_team(...).last`,
  `find_or_create_by`), so anything they later read must come from a fresh relation — never from
  `league.results`. `has_many :tours, inverse_of: :league` makes `tour.league` the caller's League
  object, so a preloaded association (e.g. `manage#refresh` doing `league.results.each(&:reset_stats)`)
  leaks stale zeros into `history` while the table columns stay correct.
- The React app persists react-query results to `localStorage` (`app/client/bootstrap/useQueryClient.ts`,
  `maxAge` 1 day), busted ONLY when `buster: packageJson.version` changes. So whenever you change the
  SHAPE of any `/api/*` JSON response (add/rename a field the client reads), BUMP `version` in
  `package.json` — otherwise a full reload keeps serving the stale cached payload (missing the new
  field) for up to a day, and the change silently doesn't take effect in the browser.
- Live scores are FotMob-only, gated by `Tournament#live_scores_enabled` (toggle in the manage module,
  NOT rails_admin). Matches are played while a tour is `locked` OR `postponed` (a rescheduled tour stays
  `postponed`, never re-locked — mirror the app-wide `locked_or_postponed?`), so BOTH count: `live_inject`
  polls `locked`+`postponed` rounds (`LIVE_TOUR_STATUSES`), and `refresh_schedule` re-pulls kickoff times
  daily for `set_lineup`+`locked`+`postponed` rounds (`SCHEDULE_TOUR_STATUSES`, skips finished matches),
  so a reschedule after lock is still picked up. FotMob's JSON API is IP-blocked — only the match-page
  HTML scrape (`#__NEXT_DATA__`) works.
- FotMob withholds `played_minutes` during a live match (streams ratings only), so the live pass gates
  on ratings (`players_data_ready?`), forces `played_minutes: 0`, and defers cleansheet to the final
  pass. Partial-appearance cleansheet (60–89') is computed from FotMob goal + substitution minutes
  (`cleansheet?`/`no_goals_while_on_pitch?`): a player keeps it if the team conceded only while he was
  off the pitch. The live pass never blanks stored scores, and `manual_lock` on a round_player preserves
  manually-set stats (incl. cleansheet).
- A live `TournamentMatch`/`NationalMatch` must be driven to `finished` by CONTINUED live polling, so
  `LiveInjector#within_window?` returns true for any `live?` match regardless of kickoff — gating live
  polling on the kickoff window alone leaves a match stuck `live` forever if a pass misses full time.
- FotMob sometimes serves a FINISHED match whose `Top stats` carry no `Minutes played` — ratings,
  goals and substitution events are all there, the one field is missing — and that alone strands the
  match on `live` forever. `match_writable?` is `match_live? || players_data_ready?`, and once the
  source says finished the first disjunct is false while the second, off `live`, demands a positive
  `played_minutes`; `FotmobPlayersData` reads that from `Top stats` only. So nothing is written: not
  the status, not the final ratings, and the round players keep the provisional live figures
  (`played_minutes` 0, cleansheet deferred) indefinitely. `tours:auto_inject` hits the same gate, and
  `Scores::ScrapeAlert` stays quiet because data DID arrive — the fetch is healthy, the payload is
  short. Wycombe 0-2 Leicester (match 25460, round 2894) sat like this for hours on 2027-01-01 while
  its eleven sibling fixtures, whose pages carried the field, closed normally. Recovering the minutes
  from the substitution events is possible (SofaScore's `played_minutes_for` already does exactly
  that); forcing the status by hand is not free — minutes stay 0, so every defender and keeper of the
  side that conceded nothing loses the cleansheet, which needs 60'.
- Manage edit forms submit EVERY field, so an empty text input saves `''` (not `nil`) over a previously
  nil column — and `a || b` / `a ?? b` fallbacks then render the blank. Normalize such columns in the
  model (`normalizes :short_name, with: ->(v) { v.strip.presence }`) rather than patching call sites.
- FotMob counts a penalty goal in BOTH the scorer's `Goals` and the keeper's `Goals conceded`, and it never
  sends `Penalty goals conceded` (0 hits across 51 keeper stat blocks) — so penalties must come from the goal
  EVENTS: the scorer's is moved `goals` → `scored_penalty`, the keeper's `Goals conceded` → `missed_penalty`
  via the on-pitch window (`sub_in`/`sub_out`), never counted twice. `conceded_penalty` is a different stat
  (the player fouled and gave a penalty away, the mirror of `penalties_won`) — don't conflate the two.
  Always skip `isPenaltyShootoutEvent`: a shootout kick is not a goal and would otherwise drive `goals` negative.
- A `RoundPlayer` is identified by (`tournament_round`, `player`) ONLY — `club_id` is an attribute, never
  part of the lookup. Create/fetch one through `RoundPlayer.for_round`, which realigns the club when the
  player has transferred; a `find_or_create_by(..., club:)` spawns a SECOND row for the same round, and the
  injector (whose `by_club` filters on `players.club_id`, the player's CURRENT club) then feeds whichever
  row Postgres hands back first, so lineups on the other one silently show 0 and the autobot substitutes a
  player who actually played — and `missed_players` stays empty, because the source entry WAS consumed.
  A unique index enforces this; keep the injector on `players.club_id` (thousands of rows have a stale
  `round_players.club_id`, and 373k older ones have none at all).
- A relation without `ORDER BY` comes back in Postgres HEAP order, and every score injection UPDATEs the row,
  which moves it — so a re-injected round jumps position. Any list a user reads must be ordered explicitly
  (`RoundPlayer.chronological` for the per-round tables on the player page); reversing an unordered relation
  in a serializer is not an order.
- Specs must not build an expectation out of a generated name: FFaker surnames and company names carry
  an apostrophe ~2% of the time, and anything that transforms the string (`CGI.escapeHTML` → `&#39;`,
  `Player#path_name` deleting it, HTML escaping in a rendered view) then makes the example fail on
  roughly one CI run in forty. Pin the name in the fixture, or compare against the transformed form.
- Telegram messages that hide a URL behind a call to action go out with `parse_mode: 'HTML'`, and then
  an unescaped `&` in a league or team name ("Bravery&Stupidity") is a 400 from the API — the user
  never receives that notification. Build such a message through `TelegramBot::HtmlMessage#html_message`,
  which escapes every interpolation, and send it with `send_html`; never call `I18n.t` + `Sender` directly.
- `Players::Manager` only refuses an unknown club when UPDATING (there it would move a real player to
  Outside on a club name we failed to resolve). CREATE must fall back to Outside instead — most players
  we add by TM id play at clubs we do not carry (lower divisions, reserve sides), and the old
  `return false unless club || national_team` made the manage page answer "Failed to create player"
  for every one of them. `club_id` already had the Outside fallback; the guard was what blocked it.
- `I18n.transliterate` has no rule for the Romanian comma-below letters (`ț` U+021B, `ș` U+0219 — a
  different codepoint from the cedilla forms it knows) and turns them into `?`, so "Moruțan" was stored
  as "Moru?an". Normalise player names through `Players::Transfermarkt::NameNormalizer#normalize_name`,
  which decomposes (NFD) and drops combining marks before transliterating.
- Never render an image with `<object data=...>`, and never name a class after ad/social vocabulary.
  Both are blocked client-side and neither shows up in our logs: an `<object>` is plugin content, which
  NoScript-style extensions refuse by default and any `object-src` CSP kills outright (the commented-out
  `policy.object_src(*aws_urls)` in `content_security_policy.rb` is the scar), and Fanboy's Social list
  carries the generic cosmetic rule `##.footer-social`, which hid the footer icons for everyone running
  it. Use `<img>` with an `onerror`/`onError` fallback (`ClubLogo` wraps the club-crest case). Before
  naming a class, check it against a filter list — `.footer-follow` is blocked too; `.footer-contacts`
  is not. The image URLs themselves are clean: no rule in EasyList/EasyPrivacy/Fanboy Social/uBO
  matches any avatar, kit or crest path, so a blocked image is a markup or class-name problem.
- SofaScore rounds a cameo shorter than a minute down to `minutesPlayed: 0` and then sends no rating
  with it, so `SofascoreMatch#build_players_hash` used to drop that player before any scoring ran: he
  reached us with no score, no card and `in_squad` only. Derive his minutes from the substitution
  events instead (`played_minutes_for`), taking the end of the spell from a red card when he never
  came off. A card alone is NOT proof of playing — a substitute can be sent off from the bench — so
  the substitution-in event is what admits him. A STARTER has no such event: his ticket is a red card
  or being taken off, and without one he stays at nought, because an unconfirmed lineup is a list of
  predicted starters and a full match each would invent minutes and a default score.
- `MatchPlayer#not_played?` drives the autobot, and it must weigh minutes as well as the score
  (`score.zero? && played_minutes.to_i.zero?`). On score alone, any player a source reports without a
  rating is replaced in every lineup he is in, even though he was on the pitch.
- `RoundPlayer#related_club` prefers the club stored on the round player over the player's own, and
  `MatchPlayer#kit_path` goes through it — so `round_player: [:club]` must stay in MatchPlayer's
  `default_scope` includes. Without it a lineup fires one `clubs` SELECT per player (33 queries for a
  39-man lineup instead of 7) while the batched `players.club` preload sits unused.
- The autobot's two passes are a plan and its execution, not two computations. `AutoBot` with
  `preview: true` stores the pairs as `{out_mp_id, in_mp_id, out, in}` in `lineups.substitutes`, and
  the apply pass carries THAT plan out — scores keep arriving between the admin's two clicks, and
  recomputing would perform swaps nobody approved. Both passes write the record, so applying without
  a preview still leaves a trace; a pair that no longer validates is logged as `[autobot] skipped`.
  Do not add a `subs_missed?` gate before calling it: that reloads every match player of the lineup
  only to decide whether to load them again, and `AutoBot` already no-ops when there is nobody to
  bring on.
- Squad lists for a national-team tournament live in `config/mantra/national_squads/<window>.csv`, and
  `rake 'national_squads:check'` diffs them against what Wikipedia lists now (newest CSV by default,
  `check[file.csv]` for a particular one). It is written for ANY such tournament — only the CSV is
  tied to one window. Three traps are already encoded in `NationalSquads::WikiParser`, each learned
  the hard way: `{{nat fs r player}}` is the "Recent call-ups" table and is NOT the squad;
  `{{nat fs break}}` only splits columns, so it cannot end the table; and template names appear both
  capitalised and not. `NationalSquads::Comparer` pairs names one-to-one — a shared given name would
  otherwise absorb two people and hide a swap behind an unchanged head count — and its `ALIASES` hold
  nickname pairs (Rodrigo Hernandez ↔ Rodri). Transliteration differences belong in the normaliser,
  never in ALIASES.
- Adding a tournament is a DATA job, not a code one: `config/mantra/tournaments.yml` and `clubs.yml`
  are read only by `db:seed` and are 15 tournaments behind production. The cron rakes are generic
  (`standings:refresh` takes every tournament with a `source_id`; `tours:live_inject` /
  `refresh_schedule` every one with `live_scores_enabled`), the calendar import is a manage-UI button
  driven by `source_id`, and `Tournament#logo_path` falls back to `uefa.png`. The one MANDATORY edit is
  `config/mantra/auctions_calendar.yml`: `Leagues::Activator#base_auctions_dates` does
  `YAML.load_file(...)[tournament.code]` and then `.last(n)` on it, so a code missing from that file is
  a `NoMethodError` the moment an admin activates the first league. Then the logo
  (`app/assets/images/tournaments/<code>.png` — `image_tag` on a missing asset takes the fees page
  down), the `welcome.fee.tournament.<code>` locales and a `.type-league` block in
  `welcome/fees.html.haml`. `sofa_number` and `source_calendar_url` are display-only leftovers.
  A club's `name` (or `full_name`) must be FotMob's spelling — `TournamentMatches::CalendarImporter`
  resolves clubs by those two columns — and `fotmob_id` must be set or `Standings::Updater` cannot
  place the club in the table. A new tournament prices every player at 1, because `Player#stats_price`
  scopes last season's `player_season_stats` to `club.tournament`; Turkey shipped that way.
- `clubs.tm_name` is legacy and must NOT be filled in for new clubs. It once verified a player's club
  against the name on his Transfermarkt page; that check now goes by the TM club id
  (`Club.for_tm_id`, which reads `tm_url`), so the column survives only as a display row on
  `manage/clubs/show`. A blank `tm_name` is the correct state, not a gap. `clubs.full_name` IS still
  functional: `TournamentMatches::CalendarImporter#club` resolves a club as
  `find_by(name:) || find_by(full_name:)`, so it is needed only where FotMob spells the club
  differently from our `name` (Leicester -> "Leicester City", Plymouth -> "Plymouth Argyle").
- `Tournament#skip_round_check` must be ON for any competition whose source numbers rounds per group
  rather than per calendar window — every national-team tournament, in practice. FotMob reports
  `general.leagueRoundName` as that group's matchday, so a team playing its first group game in our
  round 2 comes back as "1", `Scores::Injectors::FotmobMatch#correct_round?` returns false, and the
  live pass writes nothing. The failure is silent and reads like success: `correct_round?` also feeds
  `match_live?`, and `players_data_ready?` only accepts ratings while the match counts as live —
  otherwise it demands `played_minutes`, which FotMob withholds mid-match. So `match_writable?` is
  false, no score and no status reach the record, and `Tours::LiveInjector` still reports
  `with_data: 1, failures: 0` because the data did arrive, it just was not written. It is on for the
  World Cup, Champions League, Europa League and USA; the Nations League ran a whole round without
  live scores before it was switched on, and Euro, Africa Cup and Club World Cup still lack it.
- The non-React mobile web is a SEPARATE stylesheet written at 3x, not a set of breakpoints:
  `.round-portrait-page` in `tours.scss` re-declares the whole tour page in big px (row font 12px ->
  36px, logos 24 -> 72, result line-height 18 -> 54) because the page carries no `width=device-width`
  meta and the browser scales a ~1080px layout down to fit. So ANY element added to a partial shared
  with the desktop page renders at a third of its intended size there until it gets a portrait rule
  of its own — the kickoff block shipped at 10/12px and was illegible next to 36px team codes. Match
  the 3x factor, and size the new block to the row's own `line-height` (105px) or the rows around it
  grow and the column stops lining up. But the SAME partial has two homes with different budgets:
  the mantra stats section lets the row size itself, while the fanta fixtures block sits inside
  `.round-matches`, whose `.round-tournament-match-cell` is a HARD `height: 90px` with `padding:
  25px` that the portrait page never scales — 40px of content, two 20px lines and not one pixel
  more, so a block tuned for the stats section spills onto the next fixture there. Trade that
  padding for line height rather than growing the block. Check `screen.width` traps before
  measuring any of this in headless Chrome.
- The player cards in the lineup picker (`lineups/_lineup_player_item`) are `inline-block`, so the
  newline HAML emits between them renders as a ~4px gap. Any "how many fit per row" sum must add it:
  the portrait modal has 874px of usable width, and six cards of 144 need 884 — the comment claiming
  they fit was wrong by exactly the five gaps, and the row had been showing five all along. The
  picker's modal width is itself stepped (1092/940/755/572 via `max-device-width`), so check every
  step, not just the widest. Max positions on a player is 3, so `.player-positions`' three-column
  grid never wraps and the card height can be budgeted for one row of them.
- Measuring layout in headless Chrome: `screen.width` is always 800 there, so EVERY
  `max-device-width` query fires no matter the window. Rewriting them to `min-device-width` does not
  neutralise them (thresholds <= 800 still match) — rewrite to `max-width` instead, which puts the
  breakpoints back under `--window-size`. Sass also emits the media blocks in a different order than
  the source, so equal-specificity rules can win out of turn; when a measurement must be exact, force
  the container width with an injected `!important` rule rather than trusting the query. Recompile the
  stylesheet first (`Rails.application.assets['application.css']`, after `rm -rf tmp/cache/assets` —
  Sprockets will otherwise hand back the cached copy and the probe silently measures the old CSS).
- Never run two rspec processes at once: both use the same test database and `database_cleaner`
  truncates tables between examples, so the second run deadlocks
  (`PG::TRDeadlockDetected ... in truncate_tables`). The damage shows up as a handful of failures in
  files unrelated to each other and to the change under test — a different set each run — which reads
  exactly like a flake. Before blaming one, check nothing else is running (`pgrep -fl rspec`) and
  re-run alone; a single sequential run is the only result worth reporting.
- `and_return(123 => {...})` passes the hash as KEYWORDS, and `and_return` is `ruby2_keywords`-flagged,
  so from Ruby 3.4 on the stub hands back a *flagged* Hash (3.2 silently dropped the flag). The flag
  survives mutation, so once the injector's `players_hash.except!` empties it, `match.update(col: {})`
  blows up with `ArgumentError: wrong number of arguments (given 2, expected 3)` deep inside
  ActiveModel — a `DelegateClass` splat turns the flagged empty hash into *no* argument, and a
  serialized column's `Type::Serialized#changed?` then loses its third parameter. Always brace a hash
  return: `and_return({ 123 => {...} })`.
- `bundle exec rubocop | tail` never returns: RuboCop's `--server` daemon survives the run and keeps
  the stdout pipe open, so the pipeline has no EOF even though the inspection finished long ago. It
  reads exactly like a hang on a 700-file repo. Pass `--no-server`, or redirect to a file instead of
  piping.
- `link_to` does not check the scheme of the href it is given: `link_to 'x', 'javascript:alert(1)'`
  renders that string verbatim into the attribute, so any URL read from the database is a stored XSS
  waiting for the next click. Columns typed into manage forms (`clubs.tm_url`,
  `tournaments.source_calendar_url`) must go through `external_url` (ApplicationHelper), which
  returns nil for anything that is not an absolute http(s) URL; show the raw value as text in that
  case rather than dropping it, or the admin cannot see what is stored. On the way in, a URL column
  is validated with `validates :url, url: true` (`app/validators/url_validator.rb`) — the anchors
  live there, and `^`/`$` are not anchors here, they match a line.
- Never interpolate Ruby into a HAML `:javascript` filter. HTML escaping does not apply inside a
  script block, so the value crosses contexts unescaped and every scanner flags it, rightly. Render
  the value into an attribute on the element instead (`pattern`, `minlength`, `data-*`) and have the
  script read it back off the DOM — the signup form's email check does this, and it also removes the
  second copy of the rule.
- `config.load_defaults 8.1` turns **YJIT on outside development and test** (`self.yjit =
  !Rails.env.local?`), and that line is NOT in the `new_framework_defaults_8_1.rb` checklist
  Rails generates — reading the file is not enough to know what the switch does. It is a no-op
  today because production's Ruby is built without it (`ruby 3.4.13 +PRISM`, no `+YJIT`; RVM
  needs `--enable-yjit` and Rust at build time). Rebuild or replace that Ruby — the Ubuntu
  upgrade replaces the instance — and YJIT switches itself on in production, silently, with
  its own memory appetite. Decide then, do not discover it.
- **`ruby -v` does not say whether YJIT was compiled in, and `RubyVM::YJIT.enabled?` does not either.**
  The banner lists what is enabled in THAT process, so a Ruby built `--enable-yjit` still prints
  `+PRISM` alone, and `enabled?` on a plain `ruby` answers "not running here", not "not built". Both
  read exactly like a box that was built wrong, and on 2026-12-29 that is what they were reported as
  on the new production instance — which had YJIT all along. The two honest checks:
  `ruby -e 'p RubyVM::YJIT.respond_to?(:enabled?)'` for the build, `ruby --yjit -e 'p RubyVM::YJIT.enabled?'`
  for activation; `rustc --version` on the box corroborates, since YJIT cannot be built without it.
  The application needs no flag of its own — `config.load_defaults 8.1` sets `yjit = !Rails.env.local?`.
- Which build is running comes from `Fanta::Release` (`config/release.rb`): `VERSION` is the human
  release number, bumped by hand in the release PR of the same name, and `REVISION` is the SHA
  Capistrano writes into every release directory. The SHA is the one to trust — nothing maintains it
  by hand. Both feed Rollbar (`code_version`) and the manage sidebar; `REVISION` is gitignored and
  absent outside a deployed release, so expect nil locally and in CI.
- nginx reads `load_module` ONLY when the master starts, so upgrading the Passenger apt package is
  two separable events: `apt install` swaps the `.so` on disk and the package's postinst fires
  `dpkg-trigger nginx-reload` → `invoke-rc.d nginx reload`, which is a SIGHUP and keeps the OLD
  module in memory, and only `systemctl restart nginx` actually loads the new one. That makes the
  install itself zero-impact and the restart a separate, deliberate step. Do NOT verify with
  `passenger-status` — it reports the version of the agent binary it just launched off disk, so it
  announces the new version while every request is still served by the old module. The only honest
  proof is `sudo grep passenger /proc/$(cat /run/nginx.pid)/maps`: a stale master still maps the
  replaced file and the kernel marks it `(deleted)`. Expect unrelated `(deleted)` lines there too
  (`libexpat`, `libtiff` from older apt runs, and `/dev/zero`, which is just shared memory), so
  filter to the passenger line rather than counting matches.
- Changing the Ruby version is NOT repo-only: `passenger_ruby` is set twice in nginx
  (`/etc/nginx/conf.d/mod-http-passenger.conf` and `/etc/nginx/sites-enabled/fanta.conf`) and must
  be repointed at the new RVM wrapper in the same window as the deploy. On 2026-11-24 the deploy
  switched the Gemfile to 3.4.13 while both files still pointed at the 3.2.2 wrapper; Passenger
  spawned the app on the old Ruby, Bundler killed it with `Bundler::RubyVersionMismatch`, and users
  got 197 HTTP 500s over six minutes (11:39:51–11:45:58) until the config was fixed. Nothing in the
  deploy fails — the release goes green and the breakage only shows in `/var/log/nginx/error.log`
  as `Could not spawn process`.
- Phusion's apt repo uses the `signed-by` keyring layout
  (`deb [signed-by=/usr/share/keyrings/phusionpassenger.gpg] ... jammy main`) and has NO entry in
  `/etc/apt/trusted.gpg.d/`. Phusion rotates that key, so a box reverted to the old `apt-key` /
  `trusted.gpg.d` style fails with `NO_PUBKEY` on the next `apt update`; re-fetch the key into
  `/usr/share/keyrings/` rather than reaching for `apt-key`, which is deprecated and would put the
  box back in the broken shape. **But Phusion's documented key URL is not the key the repository is
  signed with.** `https://oss-binaries.phusionpassenger.com/auto-software-signing-gpg-key.txt`
  serves `561F9B9CAC40B2F7`, while every suite — `jammy` and `noble` alike — signs its `Release`
  with a SECOND key, `D870AB033FB45BD1` (fpr `C6F448ED4BC80A4E95257250D870AB033FB45BD1`, uid
  "Phusion Automated Software Signing … **SHA256 signature**"), which that URL does not carry. So
  following Phusion's own instructions on a fresh box gives `NO_PUBKEY D870AB033FB45BD1`. The key
  is already on production at `/usr/share/keyrings/phusionpassenger.gpg`, in **keybox** format —
  which is why `gpg --show-keys` on it answers "no valid OpenPGP data found" and you need
  `gpg --no-default-keyring --keyring <file> --list-keys`. Copy that file from a box that works
  rather than trusting a keyserver: it is the key that has been verifying the running Passenger. Keep the four packages (`libnginx-mod-http-passenger`, `passenger`,
  `passenger-dev`, `passenger-doc`) on `apt-mark hold` between deliberate upgrades.
- RestClient follows 301, 302 and 307 by itself but NOT 308 — it raises
  `RestClient::PermanentRedirect` instead — and FotMob answers the bare
  `/leagues/<source_id>/table` with exactly a 308 to the slugged `/leagues/<id>/table/laliga`, as a
  RELATIVE `Location`, so resolve it with `URI.join` against the url just requested.
  `Standings::FotmobParser#fetch` does this. The failure mode is silent by design: both the fetch
  and the parse are rescued into `Rails.logger.warn`, so `standings:refresh` keeps reporting
  "0 rows" and every league table on the site simply stops moving. League tables froze from
  2026-11-08 to 2026-11-28 this way. When standings look stale, check `Standing.maximum(:updated_at)`
  per tournament before suspecting the cron.
- Pulling production data is a ONE-COMMAND job: `bin/db_pull` opens the SSH tunnel to RDS, dumps
  `mantra_production`, drops and recreates `mantra_development`, restores and migrates. `bin/db_push_to_staging`
  is its counterpart. Both read the RDS host/user/password from `credentials.dig(:db_prod)` (NOT the
  `:production, :db` key `database.yml` uses) and both hard-code `/opt/homebrew/opt/postgresql@18/bin/` —
  prod is RDS Postgres 18, so the PATH `pg_dump` (13) and the one on the prod box (14) BOTH refuse it with
  a server-version mismatch. Never hand-roll a tunnel + `pg_dump`: check `bin/` for a script first.
- Never leave a one-off `bin/shakapacker` build behind when the dev server (`overmind`, `wp-client`)
  is what serves the app: Rails prefers the files in `public/entry` over the dev server, and a static
  build writes only some of them. A Nov-14 `runtime.js` (no HMR, so no `__webpack_require__.h`) next
  to a freshly built `client-bundle.js` that expects HMR takes EVERY React page down with
  `Uncaught TypeError: __webpack_require__.h is not a function`, while the Rails-rendered layout
  around it still paints — so it reads as "the React page is blank", not as a build problem.
  Restarting the dev server does not help, because the stale files are still on disk. The fix is
  `rm -rf public/entry && overmind restart wp-client wp-server`.
- An apt upgrade on prod/staging is `sudo NEEDRESTART_MODE=l DEBIAN_FRONTEND=noninteractive apt-get -y
  -o Dpkg::Options::=--force-confold -o Dpkg::Options::=--force-confdef upgrade`, never
  `full-upgrade`/`dist-upgrade`: only plain `upgrade` refuses to install NEW packages, which is the
  one thing holding `postgresql-client` at 14 instead of pulling 19 from the pgdg repo.
  `NEEDRESTART_MODE=l` keeps needrestart in list-only mode so nothing is restarted mid-run — the
  reboot at the end is what picks the changes up. Never run a blanket `apt autoremove`: on staging it
  proposes removing `libnginx-mod-*` and the geoip packages (orphaned there because staging has no
  `nginx-extras`, unlike prod), which would take nginx down. Purge specific kernels by name instead.
- To block one package from a feature SRU, pin the pocket, do NOT `apt-mark hold`: a hold blocks the
  package entirely, security updates included, and silently defeats unattended-upgrades. prod's
  `/etc/apt/preferences.d/cloud-init-hold` pins `release a=jammy-updates` to `-1`, which drops the
  26.1 candidate back to the installed 25.1.4 while `jammy-security` keeps priority 500. Check the
  result with `apt policy <pkg>` — prod's u-u Allowed-Origins are `${distro_codename}`, `-security`
  and ESM, NOT `-updates`, so a `-updates`-only pin costs nothing.
- `dpkg-query -W` lists DEINSTALLED packages too, so it wildly overcounts: prod showed 64 "kernels"
  of which 3 were installed and 118 rows were config-only leftovers. Filter on
  `${Status}` = `install ok installed` before believing any count — this is why purging "53 kernel
  packages" on staging freed 0.4 GB instead of the expected 4 GB (the other 4 GB was `/swapfile`).
- Both EC2 boxes boot Legacy BIOS, not UEFI (`/sys/firmware/efi` absent, `efibootmgr` refuses), so
  the `grub-install: warning: EFI variables cannot be set on this system / You will have to complete
  the GRUB setup manually` that the grub-efi upgrade prints is noise. The real boot path is MBR +
  `/boot/grub/grub.cfg`; verify a kernel upgrade by reading the first `menuentry` there
  (`GRUB_DEFAULT=0`) and confirming `/boot/initrd.img-<new>` was just regenerated.
- There is NO out-of-band access to either box: no IAM instance role, no aws CLI installed, local
  `aws sts get-caller-identity` has no credentials, and although `snap.amazon-ssm-agent` is active on
  both, it registers on neither (prod: "instance management role is not configured for account";
  staging: "no valid credentials could be retrieved for ec2 identity"). Only the EC2 serial console
  is left, so EBS snapshots before risky work are the USER's job in the console, not something a
  session can automate.
- Waiting for a box to come back after `reboot` cannot be a bare retry loop: once sshd stops, SSH
  answers "connection refused" INSTANTLY, so `ConnectTimeout` never applies and 40 attempts burn
  through in 16 seconds. The loop needs a real `sleep` between tries (run it with Bash
  `run_in_background` — a foreground `sleep` is blocked by the harness) and must key on `uptime -s`
  CHANGING, not on SSH merely answering: polling too early also gets a successful login to the box
  that has not gone down yet. Prod took 52 s, staging 28 s.
- Prod and staging drive SEPARATE Telegram bots, and the names lie: production is
  `@mantra_football_bot` (id 5431897914, webhook `mantrafootball.org`), staging is
  `@mantra_prod_bot` (id 5354010700, webhook `staging.mantrafootball.org`). The token comes from
  `credentials.dig(Rails.env, :telegram, :bot)` (`config/initializers/telegram_bot.rb`), so the
  environment alone decides which bot a task hits — "prod" in the staging bot's handle is the trap,
  and only `Telegram.bots[:default].get_me` tells them apart. Deploying does NOT touch either: there
  is no Telegram hook in `config/deploy.rb`, so `rake telegram:set_commands` is a manual step after
  any deploy that changes `COMMAND_MENU`. Skipping it does not break the command — the webhook
  answers a known command whether or not it is listed; the menu only governs what Telegram offers
  beside the input box. The task REPLACES the whole list per language rather than merging (staging
  had drifted to a lone `register` and an empty `uk` list), so one run also re-syncs the rest.
- `bin/db_push_to_staging` has three traps baked into it now, all found on 2026-12-10. Passenger
  keeps a connection to `mantra_staging` open, so the bare `DROP DATABASE` the script used to run
  dies with `is being accessed by other users` — nginx must be STOPPED first and leftover backends
  terminated with `pg_terminate_backend`, and nginx must come back up from a trap so a failed
  restore does not leave staging dark. The restore runs against RDS over the network and takes
  HOURS (2h40m for an 800 MB dump, versus 51s for the same dump into a local database via
  `bin/db_pull`) — do NOT size the wait off the local figure — so it is launched detached with
  `( setsid nohup ... & )` and followed through a log file; backgrounding an `a && b && c` chain
  with a bare `&` backgrounds the WHOLE chain, which is why the subshell is there. `ON_ERROR_STOP`
  is deliberately 0: aborting three hours of work on the first complaint leaves a half-populated
  database, so errors are counted afterwards instead and any at all skips the migration step.
  The script now runs `rails db:migrate` at the end (`SKIP_MIGRATE=1` opts out) — `bin/db_pull`
  always did, and the asymmetry was a real trap whenever staging ran a branch ahead of prod.
  Report the schema with `rails db:version`, not a `rails runner` one-liner: the nested quoting
  does not survive the ssh + heredoc trip, and `connection.migration_context` was removed in
  Rails 8.1.
- The SofaScore importer (`public/sofascore.user.js` → `Api::Sofascore::MatchesController`) is a
  two-step ingest, and the steps are minutes apart: `#index` lists a round's `source_match_id`s,
  then the userscript posts each match back and `#create` injects into whatever round that match
  belongs to WHEN THE POST ARRIVES. On 2026-12-07 an admin reassigned a rescheduled UPL fixture 23
  seconds before its post landed, and 31 round players were written into a round scheduled for
  June — HTTP 200, nothing logged, found days later as inflated season averages in
  `player_season_stats`. `#create` therefore REQUIRES `tournament_round_id` (the round the caller
  listed) and answers `409 round_moved`, naming the round it moved to, when they differ; a payload
  without one is `400 round_required`. Keep the two in step: a server deploy ahead of a re-installed
  userscript fails every import loudly, which is the intended direction. Scores that did land in the
  wrong round leave no trace in `tournament_matches` — look for `round_players` whose club has no
  FINISHED match in that round.
- Proving a query stopped is harder than it looks, and `pg_stat_statements` produced five different
  confident wrong answers over 2026-12-23/25. **Measure a delta between two reads, and carry a
  control you can prove is running** — every failure below reads as "the statement is gone" and also
  as "nobody is on the site", and only a live control tells them apart.
  - **Cumulative totals are history, not now.** They run from `stats_reset` (May here), so they are
    dominated by behaviour already fixed. `tournament_rounds` averaged 1.67 bn rows/day over 209 days
    and was running at a sixteenth of that.
  - **One `queryid` has several rows**, one per (userid, dbid). `WHERE queryid IN (...)` returns
    several per statement and anything that indexes them by queryid keeps whichever came last — a
    near-idle row made `BEGIN` look frozen at 8.5 M when the real figure was 52 M. Always
    `SUM(calls) ... GROUP BY queryid`.
  - **A deploy sometimes re-creates entries under new `queryid`s and sometimes does not.** On 12-24
    it did, because the table sat at 4,899 of `max` 5,000 and entries were being evicted; on 12-25 it
    did not. So neither "diff the old queryid" nor "look for a new entry" is reliable on its own —
    find the statement by text, then diff whatever queryid it has now.
  - **Pick the control for the code path you changed, not by eye.** `SELECT tours.* ... LEFT OUTER
    JOIN tournament_rounds` only runs when `tours` is *not* preloaded, so it reads zero on a healthy
    site and proves nothing. The controls that worked were the other two statements of the same
    preload (`tours`/`tournament_rounds` by `IN`), which must move if the preload runs at all.

  The confirmed result, for the shape of a good measurement: 17 minutes, `BEGIN` +2,953, the two
  preload controls +2,184 and +2,308, and the removed statement exactly **0**.
- The two security scanners are `bundle exec rake security` (brakeman + bundler-audit, the same
  two commands CI runs after RuboCop), and each has a switch that decides whether it checks
  anything at all. **Brakeman exits 0 even when it reports warnings** unless given
  `--exit-on-warn`, so a step without it is decoration. Its DEFAULT check set is also not all of
  it: `-A` adds the optional checks and takes this repo from 0 warnings to 40, so "brakeman is
  green" means the default set, not a clean bill. **bundler-audit silently passes against a stale
  `ruby-advisory-db`** — the first run here reported 2 advisories where `--update` found 105, and
  nothing in the output says which database answered. Always `--update` in CI. Suppressions live
  in `.bundler-audit.yml` with a reason and a way out per id; an id parked there without one is
  how a backlog goes invisible.
- A `before_action` on `sessions#create` runs TOO LATE to stop a sign-in. `ApplicationController`'s
  first filter is Devise's `authenticate_user!`, and on that request `allow_params_authentication!`
  has already been set, so merely reaching `current_user` authenticates **from the posted params**
  — the sign-in happens in `ApplicationController`, not in `Devise::SessionsController#create`.
  A throttle (or any other gate) added the ordinary way therefore refuses a request that is
  already authenticated: the redirect goes out, the alert is shown, and the session is established
  regardless. `SignInThrottle` passes `prepend: true` for this reason. A spec that checks only the
  redirect passes against the broken version — assert on `request.env['warden'].user`.
- A Loki `unwrap` range aggregation MUST carry its own `by (...)` (or sit inside `avg()`/`sum()`):
  `| logfmt` promotes EVERY field of a lograge line to a label (`path`, `user_id`, `allocations`,
  `status`, `db`, `view`...), so `quantile_over_time(0.95, ... | unwrap duration [5m])` groups by all
  of them and dies on `maximum number of series (500) reached`. The limit is per query, so one broken
  target blanks only its own panel and the rest of the dashboard looks fine — that is how the Spread
  panel of `config/grafana/slow_requests.json` shipped empty. Validate a dashboard by POSTing each
  target to `/api/ds/query` before importing it, not by eyeballing the result. Reading Loki needs a
  Grafana SERVICE ACCOUNT token (`~/.config/grafana/sa_token`, stack `jadechimney1698.grafana.net`,
  datasource uid `grafanacloud-logs`), which also covers `/api/dashboards/db`; the Cloud Portal
  access-policy token in `/etc/default/alloy` is `logs:write` only and answers `401 invalid scope`.
