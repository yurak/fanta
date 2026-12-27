class TourSerializer < TourBaseSerializer
  attributes :tournament_round_id
  attributes :prev_tour_id
  attributes :next_tour_id
  attributes :matches

  def prev_tour_id
    object.prev_round&.id
  end

  def next_tour_id
    object.next_round&.id
  end

  def matches
    Tours::MatchRows.call(object).map { |row| TourMatchSerializer.new(row).as_json }
  end
end
