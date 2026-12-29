# Row payload for the React round players stats page. Receives context via
# instance_options: :league_id, :national, :fanta, :deadlined.
class RoundPlayerStatsSerializer < ActiveModel::Serializer
  attributes :id
  attributes :player_id
  attributes :name
  attributes :first_name
  attributes :avatar_path
  attributes :kit_path
  attributes :position_classic_arr
  attributes :position_ital_arr
  attributes :club
  attributes :base_score
  attributes :result_score
  attributes :appearances
  attributes :main_appearances
  attributes :nationality
  attributes :picked
  attributes :team

  def avatar_path
    object.player.avatar_path
  end

  def kit_path
    instance_options[:national] ? object.player.national_kit_path : object.player.kit_path
  end

  def position_classic_arr
    positions.map { |position| Slot::POS_MAPPING[position.name] }
  end

  def position_ital_arr
    positions.map(&:name)
  end

  def club
    ClubSerializer.new(object.related_club)
  end

  def base_score
    object.score
  end

  def result_score
    object.result_score.to_d
  end

  def appearances
    return unless appearances?

    object.match_players.size
  end

  def main_appearances
    return unless appearances?

    object.match_players.count(&:real_position)
  end

  def nationality
    return unless instance_options[:national]

    object.player.nationality
  end

  def picked
    instance_options[:my_picks]&.[](object.id)
  end

  def team
    return unless instance_options[:league_id] && instance_options[:mantra]

    owner = object.player.team_by_league(instance_options[:league_id])
    return unless owner

    { id: owner.id, name: owner.human_name, logo_path: owner.logo_path }
  end

  private

  def appearances?
    instance_options[:fanta] && instance_options[:deadlined]
  end

  def positions
    @positions ||= object.positions
  end
end
