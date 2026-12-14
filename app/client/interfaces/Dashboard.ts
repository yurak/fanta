export type TourState = "open" | "in_play" | "upcoming" | "finished";

export type AuctionState = "sales" | "bids" | "live" | "upcoming";

export interface IDashboardLeague {
  id: number,
  name: string,
  logo: string,
  path: string,
}

export interface IDashboardTeam {
  id: number,
  name: string,
  logo: string,
}

export interface IDashboardTour {
  id: number,
  number: number,
  state: TourState,
  deadline: string | null,
  lineup_set: boolean,
  path: string,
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

// An IANA zone name ("Europe/Kyiv"), translated from the Rails name stored on the user, because
// that is the only form Intl accepts.
export interface IDashboardMeta {
  time_zone: string,
}

export interface IDashboardRow {
  id: number,
  league: IDashboardLeague,
  team: IDashboardTeam,
  tour: IDashboardTour | null,
  auction: IDashboardAuction | null,
}
