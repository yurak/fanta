# Lineup assistant — design

## Intent
On his own team page a manager asks, in free text, whom to field in the next tour and who is
unavailable. The app gathers the facts, Claude weighs them and answers, and code checks the answer.
The assistant advises only: it never writes to `lineups`.

First release is for admins on their own teams. Opening it to everybody is a later decision about cost.

## Findings (2026-12-27)
- There is no injury data in the database. `missed_players_data` holds players the score import could
  not match, not absentees.
- FotMob match pages, which we already scrape, list absentees of an upcoming match at
  `content.lineup.{homeTeam,awayTeam}.unavailable[]`: `id` (our `players.fotmob_id`), `name`,
  `unavailability: { type: 'injury' | 'suspension', expectedReturn: 'Late March 2027' }`.
  17 of 17 absentees on three sampled matches resolved to our players.
- A side with nobody missing has NO `unavailable` key (Casa Pia), while its hash is still present.
- `tours:refresh_schedule` already opens every unplayed match page of an open round once a day.

## Approaches
1. Free chat with web search: least code, but slow, costlier, and can lean on stale news.
2. **Chosen by the user:** we build the context, one structured LLM call, code verifies the lineup.
3. An agent with tools: more flexible, more moving parts, slower.

## Behaviour
- **Absences** are stored per player and tournament, because FotMob lists suspensions per competition,
  and refreshed by the schedule pass. Sync covers both clubs of a match at once: players of either club
  who are no longer listed lose their row of that tournament. No lineup block, or a missing side, means
  "no data": it changes nothing and the match does not count as checked. The date shown to the manager
  is the oldest check among the matches of his squad, and none while any of them was never checked.
- **Assistant tab** on the team page, after Transfers. It lists the squad's absentees without calling
  the LLM, with the date they were last checked, then a question box, then the last five questions for that
  tour, newest first. The tour is the open one, or the next inactive one when the current tour is locked.
- **A question** is saved as pending and answered by a background job; the page polls until it is
  answered or failed. A question still pending after 5 minutes reads as failed (the in-process job
  queue loses jobs on a restart).
- **Limits:** question 3..500 characters; 20 questions per user per rolling 24 hours; one pending
  question per team at a time.
- **Answer:** text in the language of the question (the manager's locale when unclear), optionally a formation with 11 players, and risks. If the
  question does not call for a full lineup, the lineup is empty.
- **Verification:** formation exists; each of its slots filled exactly once; every player belongs to the
  team, is used once and may play the slot (`Slot#positions_with_malus`); absent players are not
  fielded. On failure ask once more, naming the problems; if it fails again, show the text without a
  lineup and say that the lineup did not pass the check.
- **Failure** (API error, refusal, schema failure, no key): the question becomes failed with a generic
  localized message; the reason goes to Rollbar and the `error` column, never to the page.

## Model call
Official `anthropic` gem, `claude-opus-5-6`, effort `medium`, structured output, server-side refusal
fallback. Key: `credentials.<env>.anthropic.api_key`, or `ANTHROPIC_API_KEY`. Only football data and the
question are sent: no user names, emails or ids of users. Token usage is stored per question.

## Non-goals
Saving the lineup, fanta and national-team leagues, streaming, players on the market.
