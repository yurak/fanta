# whenever --set 'environment=development' --update-crontab

# Healthchecks.io. Every job below pings hc-ping.com AFTER it runs, carrying its exit status, so a
# job that stops running or starts crashing is noticed by something other than a user complaining.
#
# Three things in that one line are load-bearing:
#   - `;` and not `&&`, or a FAILING task never reaches the ping and the check only ever reports
#     "late" — the one state that does not say what went wrong.
#   - `HC=$?` straight after the task: `$?` read any later is the status of the `[ -n ... ]` test,
#     and every run would report success.
#   - the `[ -n "$HC_PING_KEY" ]` guard: with no key the line is exactly what it was before this
#     existed, so staging and any fresh box are unaffected rather than broken.
#
# `-fs` and not Healthchecks' suggested `-fsS`: the box has no MTA, so anything a cron job prints
# becomes a "No MTA installed, discarding output" line in syslog, and a failing ping on the
# every-minute job would be ~1440 of them a day on a 16G disk. A ping that never arrives is not
# silent anyway — the check goes late, which is the whole point of having it.
#
# The timeout budget is deliberately small (`-m 5 --retry 1`, so ~11s at worst instead of ~47s).
# These lines run as often as every minute and nothing but `tours:live_inject` holds a lock, so a
# long ping tail while hc-ping.com is unreachable is how a ping turns into overlapping rake runs.
# One lost ping on a frequent job costs nothing: the next one is a minute away.
#
# The key is NOT in this repo and not in the crontab. It lives in `~/.profile` on the box as
# `export HC_PING_KEY=...`, which the `/bin/bash -l -c` wrapper whenever generates already sources.
# `?create=1` provisions the check on its first ping, so the slugs below are the only place the
# check names are written down — period and grace are then set per check in the UI, and THAT is the
# configuration: the ping is only plumbing, the grace window is what defines "late".
#
# What this cannot see: a job that runs, exits 0 and does nothing. `standings:refresh` exited 0 on
# every one of the 20 days the league tables were frozen. Teaching that one and `tours:live_inject`
# to fail is a separate change, and until it lands their green checks mean less than the others.
job_type :rake_checked,
         'cd :path && :environment_variable=:environment bundle exec rake :task --silent :output; ' \
         'HC=$?; [ -n "$HC_PING_KEY" ] && curl -fs -m 5 --retry 1 -o /dev/null ' \
         '"https://hc-ping.com/$HC_PING_KEY/:slug/$HC?create=1"'

# Lock tours by deadline
every 5.minutes do
  rake_checked 'tours:lock_deadline', slug: 'tours-lock-deadline'
end

# Clone missed lineups and generate not-in-squad players for locked tours
every '1,6,11,16,21,26,31,36,41,46,51,56 * * * *' do
  rake_checked 'tours:generate_lineups', slug: 'tours-generate-lineups'
end

# Auto-close tours
every '20 * * * *' do
  rake_checked 'tours:auto_close', slug: 'tours-auto-close'
end

# Auto-inject scores for moderated tours
every '55 * * * *' do
  rake_checked 'tours:auto_inject', slug: 'tours-auto-inject'
end

# Live-inject scores for in-progress matches (live_scores_enabled tournaments).
# 15 min, not less: FotMob serves the page with max-age=600 + stale-while-revalidate=200, so a step
# inside 600-800s is answered with the copy our previous poll created — one interval behind, always.
every 15.minutes do
  rake_checked 'tours:live_inject', slug: 'tours-live-inject'
end

# Refresh kickoff times for just-opened rounds (live_scores_enabled tournaments)
every 30.minutes do
  rake_checked 'tours:refresh_schedule', slug: 'tours-refresh-schedule'
end

# Send pending notifications by Telegram bot
every :minute do
  rake_checked 'notifications:send_pending', slug: 'notifications-send-pending'
end

# Ask monobank about invoices whose webhook never came (it is not sent for an expired one at all)
every '2,7,12,17,22,27,32,37,42,47,52,57 * * * *' do
  rake_checked 'payments:sync', slug: 'payments-sync'
end

# Notice refunds made in the monobank cabinet whose webhook was lost
every '25 3 * * *' do
  rake_checked 'payments:sync_refunds', slug: 'payments-sync-refunds'
end

# Send notifications by Telegram bot before tour deadline (5, 3, 2 and 1 hours out).
every 5.minutes do
  rake_checked 'tg:send_tour_deadline', slug: 'tg-send-tour-deadline'
end

# Remind managers before the auction sales deadline.
every '10,40 * * * *' do
  rake_checked 'tg:send_auction_sales_deadline', slug: 'tg-send-auction-sales-deadline'
end

# Send notifications by Telegram bot before auction round deadline
every '5,35 * * * *' do
  rake_checked 'tg:send_auction_round_deadline', slug: 'tg-send-auction-round-deadline'
end

# Send daily deadline schedule to users for whom it is 9:45 AM in their timezone
every '45 * * * *' do
  rake_checked 'tg:send_daily_schedule', slug: 'tg-send-daily-schedule'
end

# Save messages from Telegram Bot (works only when webhooks disabled)
# every '20 * * * *' do
#   rake 'tg:save_messages'
# end

# Sell players from teams by deadline for auctions with sales status.
every '1,6,11,16,21,26,31,36,41,46,51,56 * * * *' do
  rake_checked 'transfers:outgoing_active_league', slug: 'transfers-outgoing-active-league'
end

# Process auction rounds by deadline
every 2.minutes do
  rake_checked 'auction_rounds:process', slug: 'auction-rounds-process'
end

# Open auction dropping phase
every '15,45 * * * *' do
  rake_checked 'auctions:start_sales', slug: 'auctions-start-sales'
end

every :sunday, at: '4:20 am' do
  rake_checked 'tmp:cache:clear', slug: 'tmp-cache-clear'
end

# League tables for the tour stats column and the lineup page tab. Twice a day is enough: the table
# only moves on match days, and a stale row still reads correctly (Standings::Updater never wipes on
# a failed fetch).
every '40 4,23 * * *' do
  rake_checked 'standings:refresh', slug: 'standings-refresh'
end
