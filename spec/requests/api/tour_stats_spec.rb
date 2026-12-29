require 'swagger_helper'

# Separate from tours_spec.rb: the blocks below the fixtures are their own
# resource, and they need a round that has been played, which the tour specs
# deliberately do not build.
RSpec.describe 'Tour stats' do
  path '/api/tours/{id}/stats' do
    parameter name: 'id', in: :path, type: :string, description: 'Tour id'

    get('show the blocks below the round fixtures') do
      tags 'Tours'
      consumes 'application/json'
      produces 'application/json'

      response 200, 'Success' do
        let(:tour) { create(:closed_tour) }
        let(:round) { tour.tournament_round }
        let!(:lineup) { create(:lineup, :with_team_and_score_seven, tour: tour) }
        # Given a kick-off, which puts it ahead of the ones the lineup trait
        # creates along the way: those carry no date and sort to the back.
        let!(:fixture) do
          create(:tournament_match, tournament_round: round, host_score: 2, guest_score: 1,
                                    status: :finished, date: '2026-01-02', time: '17:00')
        end
        let!(:standing) do
          create(:standing, tournament: round.tournament, season: round.season, position: 1, club: create(:club))
        end
        let(:id) { tour.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour_stats' } }

        run_test! do |response|
          data = JSON.parse(response.body)['data']

          pick = data['best_picks'].first
          expect(pick['team']['id']).to eq lineup.team_id
          expect(pick['score']).to be_positive
          # The club he plays for, which the row draws beside his name; the
          # squad that fielded him is the team above, drawn before his score.
          club = MatchPlayer.find(pick['id']).round_player.related_club
          expect(pick['club']['id']).to eq club.id

          expect(data['fixtures'].first['id']).to eq fixture.id
          expect(data['fixtures'].first['host']['code']).to eq fixture.host_club.code
          expect(data['fixtures'].first['kickoff_at']).to be_present

          expect(data['round_number']).to eq round.number
          expect(data['tournament']['id']).to eq round.tournament_id

          expect(data['standings'].first['position']).to eq 1
          expect(data['standings'].first['club']['id']).to eq standing.club_id
        end
      end

      response 200, 'A round nobody has played yet carries no picks' do
        let!(:tour) { create(:set_lineup_tour) }
        let!(:lineup) { create(:lineup, :with_team_and_score_seven, tour: tour) }
        let(:id) { tour.id }

        schema type: :object, properties: { data: { '$ref' => '#/components/schemas/tour_stats' } }

        run_test! do |response|
          # The scores exist in the database before the deadline, but reading
          # them off a round still open would give away every rival's hand.
          expect(JSON.parse(response.body)['data']['best_picks']).to eq []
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
