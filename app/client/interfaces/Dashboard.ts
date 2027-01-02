// `postponed` is a rescheduled round: locked like one in play, scored like one in play, and told
// apart only so the card can say the matches are still ahead rather than under way.
export type TourState = "open" | "in_play" | "postponed" | "upcoming" | "finished";

export type AuctionState = "sales" | "bids" | "live" | "upcoming";

// A fanta league ranks every manager against every other instead of pairing them into fixtures,
// and never holds an auction — so the mode decides both how the round line is drawn and whether
// the auction line exists at all.
export type LeagueMode = "mantra" | "fanta";

export interface IDashboardLeague {
  id: number,
  name: string,
  mode: LeagueMode,
  logo: string,
  path: string,
}

export interface IDashboardTeam {
  id: number,
  name: string,
  code: string,
  logo: string,
}

// A league shows up to two rounds at once -- a locked one being scored and the next one already
// open, or the two group rounds a Champions League league runs side by side -- so the fixture
// belongs to the round rather than to the card.
export interface IDashboardTour {
  id: number,
  number: number,
  state: TourState,
  deadline: string | null,
  lineup_set: boolean,
  path: string,
  match: IDashboardMatch | null,
}

// `number` is nullable in the schema, and `month` is all an auction nobody has dated yet carries:
// a string like "February, 2026" written from the season calendar.
export interface IDashboardAuction {
  id: number,
  number: number | null,
  state: AuctionState,
  deadline: string | null,
  month: string | null,
  round_number: number | null,
  path: string,
}

// A fanta league has no fixtures, so `opponent` and the opponent's figures are null there and the
// card shows the manager's own score alone. `path` is null for the same reason — there is no match
// page to open. Goals are a mantra idea and travel with the opponent; `position` is the opposite,
// and is null for a mantra lineup — only a fanta round ranks every manager against every other.
export interface IDashboardMatch {
  id: number | null,
  opponent: { id: number, name: string, code: string, logo: string } | null,
  my_score: number | null,
  my_goals: number | null,
  opponent_score: number | null,
  opponent_goals: number | null,
  position: number | null,
  path: string | null,
  my_played: number | null,
  opponent_played: number | null,
}

// An IANA zone name ("Europe/Kyiv"), translated from the Rails name stored on the user, because
// that is the only form Intl accepts.
export interface IDashboardMeta {
  time_zone: string,
}

export interface IDashboardRow {
  id: number,
  league: IDashboardLeague,
  team: IDashboardTeam,
  tours: IDashboardTour[],
  auction: IDashboardAuction | null,
}
