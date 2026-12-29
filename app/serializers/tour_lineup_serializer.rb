class TourLineupSerializer < ActiveModel::Serializer
  attributes :team
  attributes :lineup_id
  attributes :score

  delegate :lineup_id, :score, to: :object

  def team
    { id: object.team.id, name: object.team.human_name, logo_path: object.team.logo_path }
  end
end
