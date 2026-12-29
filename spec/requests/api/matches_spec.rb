require 'swagger_helper'

RSpec.describe 'Matches' do
  path '/api/matches/{id}' do
    parameter name: 'id', in: :path, type: :string, description: 'Match id'

    get('read one match') do
      tags 'Matches'
      produces 'application/json'
      description 'Both lineups of a fanta match, the round it belongs to, and the round\'s ' \
                  'other matches. Lineups and scores appear only once the round is deadlined.'

      response 200, 'Success' do
        let(:tour) { create(:closed_tour) }
        let(:team) { create(:team, league: tour.league) }
        let(:rival) { create(:team, league: tour.league) }
        let!(:match) { create(:match, :with_lineups_host_win, tour: tour, host: team, guest: rival) }
        let(:id) { match.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/match' } }

        run_test! do |response|
          body = JSON.parse(response.body)['data']

          expect(body['deadlined']).to be true
          expect(body['host']['team']['id']).to eq team.id
          expect(body['host']['starters'].size).to eq 11
          expect(body['round_matches'].first['current']).to be true

          # The pitch colours a chip by its code, and the app's table is keyed
          # on the classic names rather than the Italian ones stored.
          codes = body['host']['starters'].flat_map { |player| player['slot']['positions'] }
          expect(codes).to all(be_in(%w[GK CB LB RB WB DM CM AM W FW ST]))

          # A player off the pitch has no slot, so the app colours his chips
          # from the positions he holds instead.
          starter = body['host']['starters'].first
          expect(starter['player_positions']).to all(be_in(%w[GK CB LB RB WB DM CM AM W FW ST]))
          expect(starter['status']).to eq 'scored'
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
