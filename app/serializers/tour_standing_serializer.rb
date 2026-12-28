class TourStandingSerializer < ActiveModel::Serializer
  attributes :position
  attributes :zone_color
  attributes :club
  attributes :display_name
  attributes :played
  attributes :wins
  attributes :draws
  attributes :losses
  attributes :goals_for
  attributes :goals_against
  attributes :points
  attributes :live_result

  delegate :position, :zone_color, :display_name, :played, :wins, :draws, :losses,
           :goals_for, :goals_against, :points, to: :standing

  def club
    return unless standing.club

    { id: standing.club.id, code: standing.club.code, name: standing.club.name,
      logo_path: standing.club.logo_path }
  end

  delegate :live_result, to: :object

  private

  def standing
    object.standing
  end
end
