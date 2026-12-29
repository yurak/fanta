class MatchSideSerializer < ActiveModel::Serializer
  attributes :team
  attributes :score
  attributes :goals
  attributes :players_with_score
  attributes :module_name
  attributes :defence_bonus
  attributes :starters
  attributes :subs
  attributes :not_in_squad

  delegate :score, :goals, :players_with_score, :module_name, :defence_bonus, to: :object

  def team
    MatchSerializer.team_hash(object.team)
  end

  def starters
    object.starters.map { |slotted| MatchPlayerSerializer.new(slotted) }
  end

  def subs
    object.subs.map { |slotted| MatchPlayerSerializer.new(slotted) }
  end

  def not_in_squad
    object.not_in_squad.map { |slotted| MatchPlayerSerializer.new(slotted) }
  end
end
