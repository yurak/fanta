class TourMatchSerializer < ActiveModel::Serializer
  attributes :id
  attributes :host
  attributes :guest

  def id
    object.match.id
  end

  def host
    side(object.host)
  end

  def guest
    side(object.guest)
  end

  private

  def side(entry)
    {
      id: entry.team.id,
      code: entry.team.code,
      human_name: entry.team.human_name,
      logo_path: entry.team.logo_path,
      lineup_set: entry.lineup_set,
      score: entry.score,
      goals: entry.goals,
      played: entry.played
    }
  end
end
