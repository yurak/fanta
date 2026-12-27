class DivisionLevelSerializer < ActiveModel::Serializer
  attributes :id
  attributes :level
  attributes :leagues

  def leagues
    division_leagues.map do |league|
      LeagueBaseSerializer.new(league, results: true, leagues_with_results: leagues_with_results)
    end
  end

  private

  def division_leagues
    @division_leagues ||= League.includes(:division).joins(:division)
                                .preload(ordered_results: :team)
                                .by_season(instance_options[:season_id])
                                .by_tournament(instance_options[:tournament_id])
                                .where(divisions: { level: object.level })
                                .order('divisions.number')
                                .to_a
  end

  def leagues_with_results
    @leagues_with_results ||= division_leagues.select { |league| league.ordered_results.any? }
                                              .to_set(&:id)
  end
end
