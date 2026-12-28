require 'swagger_helper'

# The documented contract of the round players endpoint, which is what the
# Flutter client is generated from.
#
# Separate from round_players_spec.rb, which covers the filters and predates
# rswag here: RSpec/MultipleMemoizedHelpers counts a file's `let`s across
# sibling groups, so two more in that file push its existing groups over the
# limit.
RSpec.describe 'Round players' do
  let(:tournament) { create(:fanta_tournament) }
  let(:tournament_round) { create(:tournament_round, tournament: tournament) }

  path '/api/tournament_rounds/{tournament_round_id}/round_players' do
    parameter name: 'tournament_round_id', in: :path, type: :string, description: 'Tournament round id'

    get('list the players of a round') do
      tags 'Round players'
      produces 'application/json'
      description 'Ordered by result_score, best first, unless order[field] says otherwise.'

      parameter name: :filter, in: :query, style: 'deepObject', type: :object, required: false, schema: {
        type: :object,
        properties: {
          league_id: { type: :integer, example: 689,
                       description: 'Does not filter the rows: it fills in `team` and `picked`' },
          name: { type: :string, example: 'Nunez' },
          club_id: { type: :array, items: { type: :integer, example: 26 }, example: [26, 44] },
          position: { type: :array, items: { type: :string, example: 'ST' }, example: %w[ST AM] }
        }
      }
      parameter name: :order, in: :query, style: 'deepObject', type: :object, required: false, schema: {
        type: :object,
        properties: {
          field: { type: :string, example: 'base_score',
                   description: 'Available options: name, club, base_score, appearances, main_appearances' },
          direction: { type: :string, example: 'desc', description: 'Available options: asc, desc' }
        }
      }
      parameter name: :page, in: :query, style: 'deepObject', type: :object, required: false, schema: {
        type: :object,
        properties: {
          number: { type: :integer, example: 1 },
          size: { type: :integer, example: 5 }
        }
      }

      let(:tournament_round_id) { tournament_round.id }

      response 200, 'Success' do
        schema type: :object,
               properties: {
                 data: { type: :array, items: { '$ref' => '#/components/schemas/round_player_stats' } },
                 meta: { '$ref' => '#/components/schemas/list_meta' }
               }

        let!(:best) { create(:round_player, :with_score_six, tournament_round: tournament_round) }

        run_test! do |response|
          expect(JSON.parse(response.body)['data'].pluck('id')).to eq [best.id]
        end
      end
    end
  end
  path '/api/tournament_rounds/{tournament_round_id}/round_players/meta' do
    parameter name: 'tournament_round_id', in: :path, type: :string, description: 'Tournament round id'

    get('what the round players page filters on') do
      tags 'Round players'
      produces 'application/json'
      description 'The round, the leagues playing it and the clubs with a player in it.'

      let(:tournament_round_id) { tournament_round.id }

      response 200, 'Success' do
        schema type: :object,
               properties: { data: { '$ref' => '#/components/schemas/round_players_meta' } }

        run_test! do |response|
          data = JSON.parse(response.body)['data']

          expect(data['number']).to eq tournament_round.number
          expect(data['fanta']).to be true
        end
      end
    end
  end
end
