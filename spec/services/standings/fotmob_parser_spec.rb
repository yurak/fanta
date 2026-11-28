require 'rails_helper'

RSpec.describe Standings::FotmobParser do
  subject(:parse) { described_class.call(tournament) }

  let(:tournament) { create(:tournament, source_id: 441) }
  let(:row) do
    { 'idx' => 1, 'id' => 1_181_312, 'name' => 'Polissya Zhytomyr', 'played' => 6, 'wins' => 5,
      'draws' => 0, 'losses' => 1, 'scoresStr' => '14-5', 'pts' => 15, 'qualColor' => '#FFD908' }
  end

  def page(data)
    payload = { props: { pageProps: { table: [{ data: data }] } } }.to_json
    "<html><body><script id=\"__NEXT_DATA__\">#{payload}</script></body></html>"
  end

  before { allow(RestClient::Request).to receive(:execute).and_return(page({ 'table' => { 'all' => [row] } })) }

  it 'normalizes the row' do
    expect(parse.first).to eq(position: 1, fotmob_team_id: 1_181_312, team_name: 'Polissya Zhytomyr',
                              played: 6, wins: 5, draws: 0, losses: 1, goals_for: 14,
                              goals_against: 5, points: 15, zone_color: '#FFD908')
  end

  it 'reads the table page of the league in source_id' do
    parse

    expect(RestClient::Request).to have_received(:execute)
      .with(hash_including(url: 'https://www.fotmob.com/leagues/441/table'))
  end

  context 'with a composite table (conferences plus an overall one)' do
    let(:east) { row.merge('name' => 'Nashville SC') }
    let(:west) { row.merge('idx' => 1, 'name' => 'Vancouver Whitecaps') }
    let(:data) do
      { 'composite' => true,
        'tables' => [{ 'leagueName' => 'Eastern', 'table' => { 'all' => [east] } },
                     { 'leagueName' => 'Western', 'table' => { 'all' => [west] } },
                     { 'leagueName' => 'Supporters Shield', 'table' => { 'all' => [east, west] } }] }
    end

    before { allow(RestClient::Request).to receive(:execute).and_return(page(data)) }

    it 'takes the widest table so every club is present exactly once' do
      expect(parse.pluck(:team_name)).to eq(['Nashville SC', 'Vancouver Whitecaps'])
    end
  end

  context 'without a source_id' do
    let(:tournament) { create(:tournament, source_id: nil) }

    it { is_expected.to eq([]) }

    it 'does not call out' do
      parse

      expect(RestClient::Request).not_to have_received(:execute)
    end
  end

  context 'when FotMob answers with nothing usable' do
    before { allow(RestClient::Request).to receive(:execute).and_return('<html></html>') }

    it { is_expected.to eq([]) }
  end

  # RestClient follows 301, 302 and 307 on its own but not 308, and the bare table url is exactly
  # what FotMob answers with a 308 to the slugged one. Unhandled, it froze every league table.
  describe 'a 308 on the bare table url' do
    let(:bare_url) { 'https://www.fotmob.com/leagues/441/table' }
    let(:slug_url) { 'https://www.fotmob.com/leagues/441/table/premier-league' }

    def permanent_redirect(location)
      RestClient::PermanentRedirect.new(instance_double(RestClient::Response, headers: { location: location }))
    end

    def answer(url, with:)
      stub = allow(RestClient::Request).to receive(:execute).with(hash_including(url: url))
      with.is_a?(String) ? stub.and_return(with) : stub.and_raise(with)
    end

    before { answer(slug_url, with: page({ 'table' => { 'all' => [row] } })) }

    context 'with an absolute Location' do
      before { answer(bare_url, with: permanent_redirect(slug_url)) }

      it 'parses the table behind the redirect' do
        expect(parse.pluck(:team_name)).to eq(['Polissya Zhytomyr'])
      end

      it 'asks for the slugged url' do
        parse

        expect(RestClient::Request).to have_received(:execute).with(hash_including(url: slug_url))
      end
    end

    # A Location header is allowed to be a path, and FotMob's is.
    context 'with a relative Location' do
      before { answer(bare_url, with: permanent_redirect('/leagues/441/table/premier-league')) }

      it 'resolves it against the url it asked for' do
        expect(parse.pluck(:team_name)).to eq(['Polissya Zhytomyr'])
      end
    end

    context 'with no Location to follow' do
      before { answer(bare_url, with: permanent_redirect(nil)) }

      it { is_expected.to eq([]) }
    end

    context 'when the redirect never settles' do
      before { answer(bare_url, with: permanent_redirect(bare_url)) }

      it { is_expected.to eq([]) }

      it 'stops instead of looping forever' do
        parse

        expect(RestClient::Request).to have_received(:execute)
          .with(hash_including(url: bare_url)).exactly(described_class::MAX_REDIRECTS + 1).times
      end
    end
  end
end
