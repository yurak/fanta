FactoryBot.define do
  factory :player_absence do
    player
    tournament { Tournament.first || association(:tournament) }
    kind { :injury }
    expected_return { 'Late March 2027' }
  end
end
