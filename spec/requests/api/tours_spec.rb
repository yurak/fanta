require 'swagger_helper'

RSpec.describe 'Tours' do
  path '/api/leagues/{league_id}/tours' do
    parameter name: 'league_id', in: :path, type: :string, description: 'League id'

    get('list league tours') do
      tags 'Tours'
      consumes 'application/json'
      produces 'application/json'

      response 200, 'Success' do
        let!(:league) { create(:league) }
        # Created out of order on purpose: that is how they arrive whenever a
        # fixture is rescheduled.
        let!(:tours) { [3, 1, 2].map { |number| create(:tour, league: league, number: number) } }
        let(:league_id) { league.id }

        schema type: :object,
               properties: {
                 data: { type: :array, items: { '$ref' => '#/components/schemas/tour_base' } }
               }

        run_test! do |response|
          body = JSON.parse(response.body)

          # By number, not by id: the strip at the top of the round page reads
          # left to right.
          expect(body['data'].pluck('number')).to eq [1, 2, 3]
          expect(body['data'].pluck('id')).to eq tours.sort_by(&:number).map(&:id)
        end
      end

      response 404, 'Not found' do
        let(:league_id) { 'invalid' }

        schema '$ref' => '#/components/schemas/error_not_found'

        run_test!
      end
    end
  end

  path '/api/tours/{id}' do
    parameter name: 'id', in: :path, type: :string, description: 'Tour id'

    get('show tour') do
      tags 'Tours'
      consumes 'application/json'
      produces 'application/json'

      response 200, 'Success' do
        let!(:tour) { create(:closed_tour, number: 2) }
        let!(:neighbours) { [1, 3].map { |number| create(:tour, league: tour.league, number: number) } }
        let!(:match) { create(:match, :with_lineups, tour: tour) }
        let(:id) { tour.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          data = JSON.parse(response.body)['data']

          expect(data['number']).to eq 2
          expect(data['status']).to eq 'closed'
          expect(data.values_at('prev_tour_id', 'next_tour_id')).to eq neighbours.map(&:id)

          side = data['matches'].first['host']
          expect(data['matches'].first['id']).to eq match.id
          expect(side['id']).to eq match.host_id
          expect(side['lineup_set']).to be true
          expect(side['score']).to be_positive

          # A mantra round draws the pairings here and the fixtures in its
          # stats tail, so both of the fanta blocks stay empty.
          expect(data['fanta']).to be false
          expect(data['fixtures']).to eq []
          expect(data['lineups']).to eq []
        end
      end

      response 200, 'A fanta round carries the fixtures and the squads, which replace the pairings' do
        let!(:tour) { create(:closed_tour) }
        let(:id) { tour.id }

        # Built here rather than in let!: the group is at its ceiling of
        # memoized helpers, and none of these is read by name.
        before do
          tour.tournament_round.tournament.update(mode: :fanta)
          create(:tournament_match, tournament_round: tour.tournament_round, date: '2026-01-02', time: '20:00')
          create(:tournament_match, tournament_round: tour.tournament_round, date: '2026-01-02', time: '17:00')
          create(:lineup, tour: tour, team: create(:team, league: tour.league), final_score: 61.5)
          create(:team, league: tour.league)
        end

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          data = JSON.parse(response.body)['data']

          expect(data['fanta']).to be true
          expect(data['matches']).to eq []
          expect(data['fixtures'].pluck('kickoff_time')).to eq %w[17:00 20:00]
          expect(data['fixtures'].first['host']['name']).to be_present

          expect(data['lineups'].first['score']).to eq 61.5
          expect(data['lineups'].first['team']['name']).to eq tour.lineups.first.team.human_name
          # The squad that fielded nobody comes last, and with no figure at all.
          expect(data['lineups'].last.values_at('lineup_id', 'score')).to eq [nil, nil]
        end
      end

      response 200, 'A fanta round of national teams reads its fixtures from the other table' do
        let!(:tour) { create(:closed_tour) }
        let(:id) { tour.id }

        before do
          tour.tournament_round.tournament.update(mode: :fanta)
          create(:national_match, tournament_round: tour.tournament_round)
        end

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          host = JSON.parse(response.body)['data']['fixtures'].first['host']
          team = tour.tournament_round.national_matches.first.host_team

          expect(host['id']).to eq team.id
          expect(host['name']).to eq team.name
          # A national team is drawn as a flag, so it carries no crest.
          expect(host['flag_code']).to eq team.code
          expect(host['logo_path']).to be_nil
        end
      end

      response 200, 'A round nobody has played yet carries no scores' do
        let!(:tour) { create(:set_lineup_tour) }
        let!(:match) { create(:match, :with_lineups, tour: tour) }
        let(:id) { tour.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          side = JSON.parse(response.body)['data']['matches'].first['host']

          # The eleven is in, so the tick shows -- but a score before kick-off
          # would be a number the reader could only misread.
          expect(side['lineup_set']).to be true
          expect(side['score']).to be_nil
          expect(side['goals']).to be_nil
          expect(side['played']).to be_nil
        end
      end

      response 200, 'A round being played reports how many of the eleven already have a score' do
        let!(:tour) { create(:locked_tour) }
        let!(:match) { create(:match, tour: tour) }
        let(:id) { tour.id }

        before do
          lineup = create(:lineup, tour: tour, team: match.host)
          create_list(:match_player, 7, :with_score, lineup: lineup, real_position: 'W/A')
        end

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          sides = JSON.parse(response.body)['data']['matches'].first

          expect(sides['host']['played']).to eq 7
          expect(sides['guest']['played']).to be_nil
        end
      end

      response 200, 'A team with no lineup is reported as such' do
        let!(:tour) { create(:closed_tour) }
        let!(:match) { create(:match, tour: tour) }
        let(:id) { tour.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          side = JSON.parse(response.body)['data']['matches'].first['guest']

          expect(side['lineup_set']).to be false
          expect(side['score']).to be_nil
          expect(side['goals']).to be_nil
        end
      end

      response 200, 'The first round has no previous one' do
        let!(:tour) { create(:tour, number: 1) }
        let(:id) { tour.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour' } }

        run_test! do |response|
          data = JSON.parse(response.body)['data']

          expect(data['prev_tour_id']).to be_nil
          expect(data['matches']).to eq []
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
