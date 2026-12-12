require 'swagger_helper'

RSpec.describe 'Api::Dashboard' do
  dashboard_row_schema = {
    type: :object,
    properties: {
      id: { type: :integer },
      league: { type: :object,
                properties: { id: { type: :integer }, name: { type: :string },
                              logo: { type: :string }, path: { type: :string } } },
      team: { type: :object,
              properties: { id: { type: :integer }, name: { type: :string }, logo: { type: :string } } },
      tour: { type: :object, nullable: true,
              properties: { id: { type: :integer }, number: { type: :integer }, state: { type: :string },
                            deadline: { type: :string, nullable: true }, lineup_set: { type: :boolean },
                            path: { type: :string } } },
      auction: { type: :object, nullable: true,
                 properties: { id: { type: :integer }, number: { type: :integer, nullable: true },
                               state: { type: :string }, deadline: { type: :string, nullable: true },
                               month: { type: :string, nullable: true },
                               round_number: { type: :integer, nullable: true }, path: { type: :string } } }
    }
  }

  def row
    response.parsed_body['data'].first
  end

  path '/api/dashboard' do
    get('the signed-in manager board: one row per active league') do
      tags 'Dashboard'
      produces 'application/json'

      let(:user) { create(:user) }
      let(:league) { create(:active_league, name: 'Serie A Uno') }
      let!(:team) { create(:team, user: user, league: league, human_name: 'Dynamo') }

      response 200, 'Success' do
        schema type: :object,
               properties: { data: { type: :array, items: dashboard_row_schema },
                             meta: { type: :object, properties: { time_zone: { type: :string } } } }

        before { sign_in user }

        context 'with an open tour and an auction in sales' do
          let(:round) { create(:tournament_round, tournament: league.tournament, deadline: 3.hours.from_now) }
          let!(:tour) { create(:set_lineup_tour, league: league, number: 13, tournament_round: round) }
          let!(:auction) do
            create(:auction, league: league, number: 2, status: :sales, deadline: 2.days.from_now)
          end

          run_test! do |_response|
            expect(row).to include('id' => league.id)
          end

          it 'names the league' do
            get '/api/dashboard'

            expect(row['league']['name']).to eq('Serie A Uno')
          end

          it 'points the league head at its table' do
            get '/api/dashboard'

            expect(row['league']['path']).to eq("/leagues/#{league.id}/results")
          end

          # Deadlines go out as instants, so the page has to be told which zone to render them in.
          # It is the one the manager set on his profile, as everywhere else in the app — and it is
          # translated to IANA here, because Intl in the browser does not know "Kyiv".
          it 'carries the IANA form of the manager time zone' do
            user.update!(time_zone: 'Kyiv')

            get '/api/dashboard'

            expect(response.parsed_body['meta']['time_zone']).to eq('Europe/Kyiv')
          end

          it 'falls back to the default zone when the manager never set one' do
            user.update!(time_zone: '')

            get '/api/dashboard'

            expect(response.parsed_body['meta']['time_zone']).to eq('Europe/Kyiv')
          end

          it 'names the team' do
            get '/api/dashboard'

            expect(row['team']['name']).to eq('Dynamo')
          end

          it 'reports the open tour with no lineup yet' do
            get '/api/dashboard'
            expect(row['tour']).to include('number' => 13, 'state' => 'open', 'lineup_set' => false)
          end

          it 'links the tour to its page' do
            get '/api/dashboard'

            expect(row['tour']['path']).to eq("/tours/#{tour.id}")
          end

          it 'sends a manager in sales to the sales list, not the auction page' do
            get '/api/dashboard'
            expect(row['auction']).to include(
              'state' => 'sales', 'path' => "/leagues/#{league.id}/auctions/#{auction.id}/sales"
            )
          end

          it 'flips lineup_set once a lineup exists' do
            create(:lineup, tour: tour, team: team)
            get '/api/dashboard'

            expect(row['tour']['lineup_set']).to be(true)
          end
        end

        context 'with nothing scheduled' do
          it 'still lists the league, with no tour and no auction' do
            get '/api/dashboard'
            expect(row).to include('tour' => nil, 'auction' => nil)
          end
        end

        context 'with an auction nobody has dated' do
          before { create(:auction, league: league, number: 3, status: :initial, base_date: 'February, 2026') }

          it 'falls back to the planned month' do
            get '/api/dashboard'
            expect(row['auction']).to include('state' => 'upcoming', 'month' => 'February, 2026',
                                              'deadline' => nil)
          end
        end

        context 'when the manager plays no active league' do
          before { team.update(league: create(:archived_league)) }

          it 'answers with an empty board rather than an error' do
            get '/api/dashboard'

            expect(response.parsed_body['data']).to eq([])
          end
        end
      end

      response 401, 'Unauthorized', document: false do
        run_test!
      end
    end
  end
end
