require 'swagger_helper'

RSpec.describe 'Api::Auctions' do
  path '/api/leagues/{league_id}/auctions' do
    parameter name: 'league_id', in: :path, type: :string, description: 'League id'

    get('list league auctions with their rows (main + dropping)') do
      tags 'Auctions'
      produces 'application/json'

      response 200, 'Success' do
        let(:league) { create(:league) }
        let(:league_id) { league.id }

        before do
          sign_in create(:user)
          create(:auction, league: league, status: :sales, number: 2, deadline: 3.days.from_now)
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     auctions: {
                       type: :array,
                       items: { '$ref' => '#/components/schemas/auction_entry' }
                     }
                   },
                   required: %w[auctions]
                 }
               }

        run_test! do |response|
          auctions = JSON.parse(response.body).dig('data', 'auctions')
          aggregate_failures do
            expect(auctions.size).to eq(1)
            expect(auctions.first['rows'].first).to include('href', 'title', 'status', 'status_icon')
            # The raw half of the row: what a client without our stylesheet
            # and our locale renders from.
            expect(auctions.first['rows'].pluck('kind')).to eq(%w[main dropping])
            expect(auctions.first['rows'].first).to include('auction_id', 'number', 'deadline', 'transfers_count')
          end
        end
      end

      response 404, 'League not found' do
        let(:league_id) { 'invalid' }

        before { sign_in create(:user) }

        schema '$ref' => '#/components/schemas/error_not_found'

        run_test!
      end

      response 401, 'Not signed in' do
        let(:league_id) { create(:league).id }

        schema '$ref' => '#/components/schemas/error_unauthorized'

        run_test!
      end
    end
  end
end
