class Current < ActiveSupport::CurrentAttributes
  attribute :price_season

  attribute :national_kits

  def price_season
    super || (self.price_season = Season.second_to_last)
  end

  def national_kits
    super || (self.national_kits = NationalTeam.all.to_h { |team| [team.code, team.kit_path] })
  end
end
