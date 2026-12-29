export interface ITeamOrderRow {
  id: number,
  team_name: string,
  // Both null for a team that has not joined a league yet.
  league_name: string | null,
  league_type: "mantra" | "fanta" | null,
  logo: string,
  // The competition crest and its name; both null for a team not tied to one.
  tournament_logo: string | null,
  tournament_name: string | null,
}

export interface ITeamOrderMeta {
  back_path: string,
}
