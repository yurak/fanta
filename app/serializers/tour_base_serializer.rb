class TourBaseSerializer < ActiveModel::Serializer
  attributes :id
  attributes :number
  attributes :status
  attributes :league_id
  attributes :deadline

  def deadline
    object.tournament_round&.deadline
  end
end
