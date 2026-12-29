class TourSerializer < TourBaseSerializer
  attributes :tournament_round_id
  attributes :prev_tour_id
  attributes :next_tour_id
  attribute :fanta?, key: :fanta
  attributes :matches
  attributes :fixtures
  attributes :lineups

  delegate :fanta?, to: :object

  def prev_tour_id
    object.prev_round&.id
  end

  def next_tour_id
    object.next_round&.id
  end

  def matches
    Tours::MatchRows.call(object).map { |row| TourMatchSerializer.new(row).as_json }
  end

  def fixtures
    return [] unless object.fanta?

    Tours::Fixtures.call(object).map { |match| TourFixtureSerializer.new(match).as_json }
  end

  def lineups
    return [] unless object.fanta?

    Tours::LineupRows.call(object).map { |row| TourLineupSerializer.new(row).as_json }
  end
end
