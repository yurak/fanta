class TourFixtureSerializer < ActiveModel::Serializer
  attributes :id
  attributes :host
  attributes :guest
  attributes :host_score
  attributes :guest_score
  attributes :status
  attributes :live_minute
  attributes :kickoff_at

  def host
    club(object.host_club)
  end

  def guest
    club(object.guest_club)
  end

  def kickoff_at
    object.utc_datetime
  end

  private

  def club(club)
    { id: club.id, code: club.code, name: club.name, logo_path: club.logo_path }
  end
end
