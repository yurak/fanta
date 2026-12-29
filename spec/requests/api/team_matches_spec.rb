require 'swagger_helper'

RSpec.describe 'Team matches' do
  path '/api/teams/{id}/matches' do
    parameter name: 'id', in: :path, type: :string, description: 'Team id'
    parameter name: 'league_id', in: :query, type: :string, required: false,
              description: "Season to read; defaults to the team's current league"

    get("list a team's fixtures") do
      tags 'Teams'
      produces 'application/json'
      description 'Every match the team plays in one league, by tour number, from its own side.'

      response 200, 'Success' do
        let(:tour) { create(:closed_tour) }
        let(:league) { tour.league }
        let(:team) { create(:team, league: league) }
        let(:rival) { create(:team, league: league) }
        let!(:match) { create(:match, :with_lineups_host_win, tour: tour, host: team, guest: rival) }
        let(:id) { team.id }
        let(:league_id) { nil }

        schema type: :object,
               properties: {
                 data: { type: :array, items: { '$ref' => '#/components/schemas/team_match' } }
               }

        run_test! do |response|
          row = JSON.parse(response.body)['data'].first

          expect(row['id']).to eq match.id
          expect(row['home']).to be true
          expect(row['opponent']['id']).to eq rival.id
          expect(row['tour']['number']).to eq tour.number
          expect(row['result']).to eq 'W'
          expect(row['score']).to be_present
        end
      end

      response 404, 'Not found' do
        let(:id) { 'invalid' }

        schema '$ref' => '#/components/schemas/error_not_found'

        run_test!
      end
    end
  end
end
