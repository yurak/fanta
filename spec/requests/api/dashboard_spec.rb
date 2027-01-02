require 'swagger_helper'

RSpec.describe 'Api::Dashboard' do
  dashboard_match_schema = {
    type: :object, nullable: true,
    properties: { id: { type: :integer, nullable: true },
                  opponent: { type: :object, nullable: true,
                              properties: { id: { type: :integer }, name: { type: :string },
                                            code: { type: :string }, logo: { type: :string } } },
                  my_score: { type: :number, nullable: true },
                  my_goals: { type: :integer, nullable: true },
                  my_played: { type: :integer, nullable: true },
                  opponent_score: { type: :number, nullable: true },
                  opponent_goals: { type: :integer, nullable: true },
                  opponent_played: { type: :integer, nullable: true },
                  position: { type: :integer, nullable: true },
                  path: { type: :string, nullable: true } }
  }

  dashboard_tour_schema = {
    type: :object,
    properties: { id: { type: :integer }, number: { type: :integer }, state: { type: :string },
                  deadline: { type: :string, nullable: true }, lineup_set: { type: :boolean },
                  path: { type: :string }, match: dashboard_match_schema }
  }

  dashboard_row_schema = {
    type: :object,
    properties: {
      id: { type: :integer },
      league: { type: :object,
                properties: { id: { type: :integer }, name: { type: :string }, mode: { type: :string },
                              logo: { type: :string }, path: { type: :string } } },
      team: { type: :object,
              properties: { id: { type: :integer }, name: { type: :string }, code: { type: :string },
                            logo: { type: :string } } },
      tours: { type: :array, items: dashboard_tour_schema },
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

  def first_tour
    row['tours'].first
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
            expect(first_tour).to include('number' => 13, 'state' => 'open', 'lineup_set' => false)
          end

          it 'links the tour to its page' do
            get '/api/dashboard'

            expect(first_tour['path']).to eq("/tours/#{tour.id}")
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

            expect(first_tour['lineup_set']).to be(true)
          end
        end

        context 'with a round being played' do
          let(:round) { create(:tournament_round, tournament: league.tournament, deadline: 2.hours.ago) }
          let!(:tour) { create(:locked_tour, league: league, number: 14, tournament_round: round) }
          let(:rival) { create(:team, league: league, human_name: 'Milan', code: 'MIL') }

          before do
            create(:match, tour: tour, host: team, guest: rival)
            create(:lineup, tour: tour, team: team, final_score: 85.4, final_goals: 2)
            create(:lineup, tour: tour, team: rival, final_score: 79.1, final_goals: 1)
          end

          it 'carries the fixture from the manager end of it' do
            get '/api/dashboard'

            expect(first_tour['match']).to include('my_score' => 85.4, 'my_goals' => 2,
                                                   'opponent_score' => 79.1, 'opponent_goals' => 1)
          end

          it 'names the opponent by its short code, which is what the card has room for' do
            get '/api/dashboard'

            expect(first_tour['match']['opponent']).to include('name' => 'Milan', 'code' => 'MIL')
          end

          it 'links the fixture to its match page' do
            get '/api/dashboard'

            expect(first_tour['match']['path']).to eq("/matches/#{Match.last.id}")
          end

          # The app builds its own routes and cannot use `path`, which is the web's. Without
          # these two ids the card is the one place in the app where a fixture leads nowhere.
          it 'carries the id the app needs to reach the match' do
            get '/api/dashboard'

            expect(first_tour['match']).to include('id' => Match.last.id)
          end

          it 'carries the id the app needs to reach the opponent' do
            get '/api/dashboard'

            expect(first_tour['match']['opponent']).to include('id' => rival.id)
          end

          # Mantra rounds are played as fixtures, so nobody is ranked and the card draws goals
          # rather than a place.
          it 'leaves the place empty' do
            get '/api/dashboard'

            expect(first_tour['match']['position']).to be_nil
          end
        end

        # The two rounds a manager can act on at once: the one being scored and the next one
        # already taking lineups. The card draws both, so the payload must carry both.
        context 'with a locked round and the next one already open' do
          let!(:locked) do
            create(:locked_tour, league: league, number: 14,
                                 tournament_round: create(:tournament_round, tournament: league.tournament,
                                                                             deadline: 2.hours.ago))
          end

          before do
            create(:set_lineup_tour, league: league, number: 15,
                                     tournament_round: create(:tournament_round, tournament: league.tournament,
                                                                                 deadline: 3.days.from_now))
          end

          it 'lists both, the one still open for lineups first' do
            get '/api/dashboard'

            expect(row['tours'].map { |tour| tour.values_at('number', 'state') })
              .to eq([[15, 'open'], [14, 'in_play']])
          end

          it 'gives the locked round its own fixture' do
            create(:match, tour: locked, host: team, guest: create(:team, league: league))
            create(:lineup, tour: locked, team: team, final_score: 85.4)
            get '/api/dashboard'

            expect(row['tours'].last['match']).to include('my_score' => 85.4)
          end

          it 'leaves the open round without one' do
            get '/api/dashboard'

            expect(first_tour['match']).to be_nil
          end
        end

        # The small number the tour page writes beside the score: how far through the eleven the
        # round is, so a low score reads as unfinished rather than bad.
        context 'with a round half scored' do
          let(:round) { create(:tournament_round, tournament: league.tournament, deadline: 2.hours.ago) }
          let!(:tour) { create(:locked_tour, league: league, number: 14, tournament_round: round) }
          let(:rival) { create(:team, league: league, human_name: 'Milan', code: 'MIL') }

          before do
            create(:match, tour: tour, host: team, guest: rival)
            mine = create(:lineup, tour: tour, team: team, final_score: 52.5)
            his = create(:lineup, tour: tour, team: rival, final_score: 23.0)
            create_list(:match_player, 7, :with_score, lineup: mine, real_position: 'W/A')
            create_list(:match_player, 3, :with_score, lineup: his, real_position: 'W/A')
          end

          it 'counts the players of both sides who already have a score' do
            get '/api/dashboard'

            expect(first_tour['match']).to include('my_played' => 7, 'opponent_played' => 3)
          end
        end

        # A fanta round ranks every manager against every other instead of pairing them, so there
        # is no fixture, no opponent and no goals — a place and a score.
        context 'with a fanta round being played' do
          let(:round) { create(:tournament_round, tournament: league.tournament, deadline: 2.hours.ago) }
          let!(:tour) { create(:locked_tour, league: league, number: 14, tournament_round: round) }

          before { create(:lineup, tour: tour, team: team, final_score: 76.2, position: 3) }

          it 'carries the place and the score, and no opponent' do
            get '/api/dashboard'

            expect(first_tour['match']).to include('position' => 3, 'my_score' => 76.2, 'opponent' => nil,
                                                   'id' => nil, 'path' => nil)
          end
        end

        # The card draws a fanta league differently on both counts the mode decides: the round is
        # ranked rather than paired, and the auction line is left out entirely — no fanta league on
        # production has ever held an auction, so the alternative is "none planned" under every one
        # of them for good.
        context 'when the league is fanta' do
          let(:league) { create(:active_league, name: 'Fanta Uno', tournament: create(:fanta_tournament)) }

          it 'says which mode the league is' do
            get '/api/dashboard'

            expect(row['league']['mode']).to eq('fanta')
          end
        end

        context 'with nothing scheduled' do
          it 'still lists the league, with no tour and no auction' do
            get '/api/dashboard'
            expect(row).to include('tours' => [], 'auction' => nil)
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
