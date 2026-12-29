class MatchSerializer < ActiveModel::Serializer
  attributes :id
  attributes :tour
  attributes :host
  attributes :guest
  attributes :round_matches

  def self.team_hash(team)
    { id: team.id, code: team.code, human_name: team.human_name, logo_path: team.logo_path }
  end

  attribute :deadlined do
    object.tour.deadlined?
  end

  def id
    object.match.id
  end

  def tour
    {
      id: tour_record.id,
      number: tour_record.number,
      status: tour_record.status,
      deadline: tour_record.deadline,
      league_id: tour_record.league_id,
      national: tour_record.national?,
      fanta: tour_record.tournament_round.tournament.fanta?
    }
  end

  def host
    MatchSideSerializer.new(object.host)
  end

  def guest
    MatchSideSerializer.new(object.guest)
  end

  def round_matches
    object.round_matches.map { |strip| MatchStripSerializer.new(strip) }
  end

  private

  def tour_record
    object.tour
  end
end
