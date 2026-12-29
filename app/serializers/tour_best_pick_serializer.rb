class TourBestPickSerializer < ActiveModel::Serializer
  attributes :id
  attributes :player_id
  attributes :name
  attributes :first_name
  attributes :avatar_path
  attributes :kit_path
  attributes :score
  attributes :club
  attributes :team

  def player_id
    object.player.id
  end

  def avatar_path
    object.player.avatar_path
  end

  def kit_path
    instance_options[:national] ? object.player.national_kit_path : object.kit_path
  end

  def score
    object.total_score.to_f
  end

  def club
    club = object.round_player.related_club
    return if club.nil?

    { id: club.id, code: club.code, name: club.name, logo_path: club.logo_path }
  end

  def team
    { id: object.team.id, name: object.team.human_name, logo_path: object.team.logo_path }
  end
end
