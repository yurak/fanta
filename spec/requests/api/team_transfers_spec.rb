require 'swagger_helper'

RSpec.describe 'Team transfers' do
  path '/api/teams/{id}/transfers' do
    parameter name: 'id', in: :path, type: :string, description: 'Team id'
    parameter name: 'league_id', in: :query, type: :string, required: false,
              description: "Season to read; defaults to the team's current league"

    get("list a team's transfers") do
      tags 'Teams'
      produces 'application/json'
      description 'Grouped by auction, newest auction first, with the seasons to pick from.'

      response 200, 'Success' do
        let(:league) { create(:league) }
        let(:team) { create(:team, league: league) }
        let(:auction) { create(:auction, league: league) }
        let!(:transfer) { create(:transfer, team: team, league: league, auction: auction) }
        let(:id) { team.id }
        let(:league_id) { nil }

        schema type: :object,
               properties: {
                 data: { type: :array, items: { '$ref' => '#/components/schemas/team_transfer_group' } },
                 meta: { '$ref' => '#/components/schemas/team_transfers_meta' }
               }

        run_test! do |response|
          body = JSON.parse(response.body)
          group = body['data'].first

          expect(group['auction_number']).to eq auction.number
          expect(group['transfers'].first['id']).to eq transfer.id
          expect(body['meta']['leagues'].pluck('id')).to eq [league.id]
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
