require 'swagger_helper'

RSpec.describe 'Api::TeamOrder' do
  row_schema = {
    type: :object,
    properties: {
      id: { type: :integer },
      team_name: { type: :string },
      league_name: { type: :string, nullable: true },
      league_type: { type: :string, nullable: true },
      logo: { type: :string },
      tournament_logo: { type: :string, nullable: true },
      tournament_name: { type: :string, nullable: true }
    }
  }

  let(:user) { create(:user) }
  let(:first_league) { create(:active_league, name: 'Alpha') }
  let(:second_league) { create(:active_league, name: 'Beta') }
  let!(:first_team) { create(:team, user: user, league: first_league) }
  let!(:second_team) { create(:team, user: user, league: second_league) }

  def ids
    response.parsed_body['data'].map { |row| row['id'] }
  end

  path '/api/team_order' do
    get('the manager leagues, in the order he arranged them') do
      tags 'TeamOrder'
      produces 'application/json'

      response 200, 'Success' do
        schema type: :object,
               properties: { data: { type: :array, items: row_schema },
                             meta: { type: :object, properties: { back_path: { type: :string } } } }

        before { sign_in user }

        run_test! do |_response|
          expect(ids).to eq([first_team.id, second_team.id])
        end

        it 'carries the crest of the competition each team plays in' do
          get '/api/team_order'

          expect(response.parsed_body['data'].first['tournament_logo']).to include('tournaments/')
        end

        it 'badges the league as mantra or fanta' do
          get '/api/team_order'

          expect(response.parsed_body['data'].first['league_type']).to eq('mantra')
        end

        # The crest alone does not say which competition it is, so the name travels with it and
        # becomes the hover hint.
        it 'names the competition beside its crest' do
          get '/api/team_order'

          expect(response.parsed_body['data'].first['tournament_name']).to eq(first_league.tournament.name)
        end

        # The page is opened from the profile and the arrow goes back to it; only the server knows
        # whose profile that is.
        it 'points the way back at the manager own profile' do
          get '/api/team_order'

          expect(response.parsed_body['meta']['back_path']).to eq("/users/#{user.id}")
        end

        # Nothing dragged yet means no opinion, and the oldest team leads — the order everything
        # had before this setting existed.
        it 'falls back to the order the teams were created in' do
          get '/api/team_order'

          expect(ids).to eq([first_team.id, second_team.id])
        end

        it 'leads with the team he dragged to the top' do
          second_team.update!(nav_position: 0)
          first_team.update!(nav_position: 1)
          get '/api/team_order'

          expect(ids).to eq([second_team.id, first_team.id])
        end

        # What is arranged here is the manager teams, and one of them may still be waiting on a
        # join — leaving it out would make it impossible to place.
        it 'includes a team that has no league yet' do
          loose = create(:team, user: user, league: nil)
          get '/api/team_order'

          expect(ids).to eq([first_team.id, second_team.id, loose.id])
        end

        it 'says the team has no league rather than dropping it' do
          create(:team, user: user, league: nil, tournament: nil)
          get '/api/team_order'

          expect(response.parsed_body['data'].last).to include('league_name' => nil, 'league_type' => nil)
        end

        # A team created by a join has no league until it is approved, but it already knows the
        # tournament it applied to — so the row still earns its badge and crest.
        context 'with a team still waiting on a join' do
          let(:tournament) { create(:fanta_tournament, name: 'Euro') }

          before { create(:team, user: user, league: nil, tournament: tournament) }

          it 'takes the type from the tournament it applied to' do
            get '/api/team_order'

            expect(response.parsed_body['data'].last).to include('league_name' => nil,
                                                                 'league_type' => 'fanta',
                                                                 'tournament_name' => 'Euro')
          end

          it 'still carries a crest' do
            get '/api/team_order'

            expect(response.parsed_body['data'].last['tournament_logo']).to include('tournaments/')
          end
        end

        it 'keeps a team whose league is archived' do
          second_team.update!(league: create(:archived_league))
          get '/api/team_order'

          expect(ids).to eq([first_team.id, second_team.id])
        end
      end

      response 401, 'Unauthorized', document: false do
        run_test!
      end
    end

    put('save the order') do
      tags 'TeamOrder'
      consumes 'application/json'
      produces 'application/json'
      parameter name: :body, in: :body, schema: {
        type: :object, properties: { team_ids: { type: :array, items: { type: :integer } } }
      }

      response 200, 'Success' do
        schema type: :object, properties: { data: { type: :array, items: row_schema } }

        let(:body) { { team_ids: [] } }

        before { sign_in user }

        run_test!

        it 'numbers the teams in the order they arrive' do
          put '/api/team_order', params: { team_ids: [second_team.id, first_team.id] }

          expect([second_team.reload.nav_position, first_team.reload.nav_position]).to eq([0, 1])
        end

        it 'answers with the new order' do
          put '/api/team_order', params: { team_ids: [second_team.id, first_team.id] }

          expect(ids).to eq([second_team.id, first_team.id])
        end

        # A stale tab must not be able to renumber somebody else's leagues.
        it 'ignores a team that is not his' do
          stranger = create(:team, league: first_league)

          expect { put '/api/team_order', params: { team_ids: [stranger.id] } }
            .not_to(change { stranger.reload.nav_position })
        end
      end

      response 401, 'Unauthorized', document: false do
        let(:body) { { team_ids: [] } }

        run_test!
      end
    end
  end
end
