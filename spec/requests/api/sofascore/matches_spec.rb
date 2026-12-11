RSpec.describe 'Api::Sofascore::Matches' do
  let(:token) { 'test-ingest-token' }
  let(:headers) { { 'X-Ingest-Token' => token } }

  before do
    allow(Rails.application.credentials).to receive(:sofascore_ingest_token).and_return(token)
  end

  describe 'GET /api/sofascore/matches' do
    let(:tournament_round) { create(:tournament_round) }

    before do
      create(:tournament_match, tournament_round: tournament_round, source_match_id: '14090683')
      create(:tournament_match, tournament_round: tournament_round, source_match_id: '14090684')
      create(:tournament_match, tournament_round: tournament_round, source_match_id: '')
      create(:tournament_match, source_match_id: '99999999') # different round
    end

    it 'returns the sofa ids of the round matches that have one' do
      get '/api/sofascore/matches', params: { tournament_round_id: tournament_round.id }, headers: headers

      expect(response.parsed_body['data']).to contain_exactly('14090683', '14090684')
    end

    it 'returns the round number the importer needs to read a whole round from SofaScore' do
      get '/api/sofascore/matches', params: { tournament_round_id: tournament_round.id }, headers: headers

      expect(response.parsed_body['round']).to eq(tournament_round.number)
    end

    it "returns the tournament's sofascore pair so the importer asks the admin for nothing" do
      tournament_round.tournament.update!(sofa_number: '218-97214')

      get '/api/sofascore/matches', params: { tournament_round_id: tournament_round.id }, headers: headers

      expect(response.parsed_body['ut_season']).to eq('218-97214')
    end

    it 'leaves the pair blank when the tournament has none, so the importer can ask' do
      tournament_round.tournament.update!(sofa_number: '')

      get '/api/sofascore/matches', params: { tournament_round_id: tournament_round.id }, headers: headers

      expect(response.parsed_body['ut_season']).to be_nil
    end

    it 'answers with a blank round rather than raising for an unknown id' do
      get '/api/sofascore/matches', params: { tournament_round_id: 0 }, headers: headers

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to eq('data' => [], 'round' => nil, 'ut_season' => nil)
      end
    end

    it 'rejects a missing token' do
      get '/api/sofascore/matches', params: { tournament_round_id: tournament_round.id }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'POST /api/sofascore/matches' do
    let!(:match) { create(:tournament_match, source_match_id: '14090683') }
    let(:params) do
      { sofascore_id: '14090683', tournament_round_id: match.tournament_round_id,
        base_data: '{"event":{}}', lineups_data: '{"home":{}}' }
    end

    it 'stores the fetched json on the match' do
      post '/api/sofascore/matches', params: params, headers: headers

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(match.reload).to have_attributes(base_data: '{"event":{}}', lineups_data: '{"home":{}}')
      end
    end

    it 'stores the incidents when the dumper sends them' do
      post '/api/sofascore/matches', params: params.merge(incidents_data: '{"incidents":[]}'), headers: headers

      expect(match.reload.incidents_data).to eq('{"incidents":[]}')
    end

    it 'accepts a payload without incidents so an older dumper keeps working' do
      post '/api/sofascore/matches', params: params, headers: headers

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(match.reload.incidents_data).to be_nil
      end
    end

    it 'injects the scores' do
      allow(Scores::Injectors::SofascoreMatch).to receive(:call)

      post '/api/sofascore/matches', params: params, headers: headers

      expect(Scores::Injectors::SofascoreMatch).to have_received(:call).with(match)
    end

    it 'returns 404 for an unknown sofa id' do
      post '/api/sofascore/matches', params: params.merge(sofascore_id: '00000000'), headers: headers

      expect(response).to have_http_status(:not_found)
    end

    it 'rejects an invalid token' do
      post '/api/sofascore/matches', params: params, headers: { 'X-Ingest-Token' => 'wrong' }

      expect(response).to have_http_status(:unauthorized)
    end

    # The dumper lists a round, then posts its matches back one at a time. A fixture moved between
    # those two moments would otherwise have its scores injected into whatever round it moved to,
    # silently: that is how 31 round players reached a round scheduled for June on 2026-12-07.
    context 'when the match has moved to another round since the list was read' do
      # The round the dumper listed, read before the move, which is what it posts back.
      let!(:listed_round) { match.tournament_round }
      let(:new_round) { create(:tournament_round) }
      let(:moved_params) { params.merge(tournament_round_id: listed_round.id) }

      before do
        allow(Scores::Injectors::SofascoreMatch).to receive(:call)
        match.update!(tournament_round: new_round)
      end

      it 'answers 409 instead of injecting into the round it moved to' do
        post '/api/sofascore/matches', params: moved_params, headers: headers

        expect(response).to have_http_status(:conflict)
      end

      it 'does not inject the scores' do
        post '/api/sofascore/matches', params: moved_params, headers: headers

        expect(Scores::Injectors::SofascoreMatch).not_to have_received(:call)
      end

      it 'leaves the stored json untouched' do
        post '/api/sofascore/matches', params: moved_params, headers: headers

        expect(match.reload.base_data).to be_nil
      end

      # Naming where it went is the whole point: the move was the operator's own, and this is what
      # tells him which round to import instead.
      it 'names the round it moved to' do
        post '/api/sofascore/matches', params: moved_params, headers: headers

        expect(response.parsed_body).to include('error' => 'round_moved',
                                                'tournament_round_id' => new_round.id)
      end
    end

    # A dumper that sends no round is older than this guard, and injecting it anyway would put the
    # hole straight back. The error tells the operator to re-install the userscript.
    it 'refuses a payload that names no round' do
      post '/api/sofascore/matches', params: params.except(:tournament_round_id), headers: headers

      aggregate_failures do
        expect(response).to have_http_status(:bad_request)
        expect(response.parsed_body['error']).to eq('round_required')
      end
    end
  end
end
