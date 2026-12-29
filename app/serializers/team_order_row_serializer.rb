class TeamOrderRowSerializer < ActiveModel::Serializer
  attributes :id, :team_name, :league_name, :league_type, :logo, :tournament_logo, :tournament_name

  def team_name
    object.human_name.presence || object.name
  end

  def league_name
    object.league&.division_with_name
  end

  def logo
    object.logo_path
  end

  def league_type
    competition&.mode
  end

  def tournament_name
    competition&.name
  end

  def tournament_logo
    return nil unless competition

    ActionController::Base.helpers.asset_path(competition.logo_path)
  end

  private

  def competition
    return @competition if defined?(@competition)

    @competition = object.league&.tournament || object.tournament
  end
end
