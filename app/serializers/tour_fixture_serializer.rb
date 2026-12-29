class TourFixtureSerializer < ActiveModel::Serializer
  attributes :id
  attributes :host
  attributes :guest
  attributes :host_score
  attributes :guest_score
  attributes :status
  attributes :live_minute
  attributes :kickoff_at
  attributes :kickoff_time

  def host
    side(national? ? object.host_team : object.host_club)
  end

  def guest
    side(national? ? object.guest_team : object.guest_club)
  end

  def kickoff_at
    object.utc_datetime
  end

  def kickoff_time
    object.time.presence
  end

  private

  def national?
    object.is_a?(NationalMatch)
  end

  def side(team)
    {
      id: team.id,
      code: team.code,
      name: team.name,
      logo_path: national? ? nil : team.logo_path,
      flag_code: national? ? team.code : nil
    }
  end
end
