class TourStatsSerializer < ActiveModel::Serializer
  attributes :tournament
  attributes :round_number
  attributes :best_picks
  attributes :fixtures
  attributes :standings

  def tournament
    tournament = object.tournament_round.tournament

    { id: tournament.id, name: tournament.short_name.presence || tournament.name, icon: tournament.icon }
  end

  def round_number
    object.tournament_round.number
  end

  def best_picks
    object.best_picks.map do |match_player|
      TourBestPickSerializer.new(match_player, national: instance_options[:national]).as_json
    end
  end

  def fixtures
    object.fixtures.map { |match| TourFixtureSerializer.new(match).as_json }
  end

  def standings
    object.standings.map { |row| TourStandingSerializer.new(row).as_json }
  end
end
