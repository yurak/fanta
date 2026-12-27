FactoryBot.define do
  factory :player_absence do
    player
    kind { :injury }
    expected_return { 'Late March 2027' }
  end
end
