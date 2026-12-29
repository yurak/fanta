class MatchStripSerializer < ActiveModel::Serializer
  attributes :id
  attributes :current
  attributes :host
  attributes :guest

  delegate :current, to: :object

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
    { team: MatchSerializer.team_hash(entry.team), score: entry.score, goals: entry.goals }
  end
end
