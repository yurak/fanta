require 'rails_helper'

RSpec.describe Tours::MatchRows do
  subject(:rows) { described_class.call(tour) }

  context 'with a closed round' do
    let(:tour) { create(:closed_tour) }
    let!(:match) { create(:match, :with_lineups, tour: tour) }

    it 'pairs the match with the teams that played it' do
      expect(rows.map { |row| [row.match, row.host.team, row.guest.team] })
        .to eq [[match, match.host, match.guest]]
    end

    it 'carries the score of both sides' do
      expect(rows.first).to have_attributes(
        host: have_attributes(score: be_positive),
        guest: have_attributes(score: be_positive)
      )
    end
  end

  context 'with a round still open for lineups' do
    let(:tour) { create(:set_lineup_tour) }

    before { create(:match, :with_lineups, tour: tour) }

    # The eleven is in, so the tick shows. A score before kick-off would be a
    # number the reader could only misread.
    it 'reports the lineup without a score' do
      expect(rows.first.host).to have_attributes(lineup_set: true, score: nil, goals: nil)
    end
  end

  context 'with a team that fielded nobody' do
    let(:tour) { create(:closed_tour) }

    before { create(:match, tour: tour) }

    it 'says so rather than reporting a score' do
      expect(rows.first.host).to have_attributes(lineup_set: false, score: nil, goals: nil)
    end
  end

  describe 'how many of the eleven have played' do
    let(:tour) { create(:locked_tour) }
    let(:match) { create(:match, tour: tour) }

    def field(team, scored)
      create(:lineup, tour: tour, team: team).tap do |lineup|
        scored.times { create(:match_player, :with_score, lineup: lineup, real_position: 'W/A') }
      end
    end

    it 'counts the scored players of each side' do
      field(match.host, 7)
      field(match.guest, 3)

      expect(rows.first).to have_attributes(host: have_attributes(played: 7),
                                            guest: have_attributes(played: 3))
    end

    it 'is zero for a lineup nobody has scored yet' do
      field(match.host, 0)

      expect(rows.first.host.played).to eq(0)
    end

    it 'is nil without a lineup' do
      match

      expect(rows.first.host.played).to be_nil
    end

    # Before the deadline the number would be nought for everybody, which reads as a round already
    # played and gone wrong rather than one not started.
    it 'is nil before the round is deadlined' do
      open_tour = create(:set_lineup_tour)
      create(:match, :with_lineups, tour: open_tour)

      expect(described_class.call(open_tour).first.host.played).to be_nil
    end
  end

  context 'with several matches' do
    let(:tour) { create(:closed_tour) }
    let!(:matches) { create_list(:match, 3, tour: tour) }

    def queries_in
      n = 0
      sub = ActiveSupport::Notifications.subscribe('sql.active_record') do |_name, _s, _f, _id, payload|
        n += 1 unless payload[:name].to_s =~ /SCHEMA|TRANSACTION/
      end
      yield
      ActiveSupport::Notifications.unsubscribe(sub)
      n
    end

    it 'returns them in a stable order' do
      expect(rows.map(&:match)).to eq matches.sort_by(&:id)
    end

    # The teams and their lineups must come back in a fixed number of queries
    # however many matches the round holds -- this is the page everybody
    # refreshes on a matchday.
    it 'does not query per match' do
      one = create(:closed_tour)
      create(:match, tour: one)
      for_one = queries_in { described_class.call(one) }

      expect(queries_in { described_class.call(tour) }).to eq for_one
    end
  end
end
