class TeamMatchSerializer < ActiveModel::Serializer
  attributes :id
  attributes :tour
  attributes :opponent
  attributes :home
  attributes :score
  attributes :opponent_score
  attributes :goals
  attributes :opponent_goals
  attributes :result

  delegate :home, :score, :opponent_score, :goals, :opponent_goals, :result, to: :object

  def id
    object.match.id
  end

  def tour
    {
      id: object.tour.id,
      number: object.tour.number,
      status: object.tour.status,
      deadline: object.tour.tournament_round&.deadline
    }
  end

  def opponent
    {
      id: object.opponent.id,
      code: object.opponent.code,
      human_name: object.opponent.human_name,
      logo_path: object.opponent.logo_path
    }
  end
end
