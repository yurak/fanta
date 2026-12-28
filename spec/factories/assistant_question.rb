FactoryBot.define do
  factory :assistant_question do
    team factory: %i[team with_user]
    user { team.user }
    tour { association :set_lineup_tour, league: team.league }
    question { 'Who should I field?' }
  end
end
