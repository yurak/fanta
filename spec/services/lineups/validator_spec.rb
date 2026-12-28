RSpec.describe Lineups::Validator do
  subject(:errors) { described_class.call(team, tour, ids, count) }

  let(:team) { create(:team) }
  let(:tour) { create(:set_lineup_tour) }
  let(:players) { create_list(:player, 20) }
  let(:ids) { players.map(&:id) }
  let(:count) { 20 }

  before { team.players << players }

  context 'with a full squad' do
    it { expect(errors).to eq([]) }
  end

  context 'with string ids' do
    let(:ids) { players.map { |player| player.id.to_s } }

    it { expect(errors).to eq([]) }
  end

  context 'without ids' do
    let(:ids) { nil }

    it { expect(errors).to eq([:incomplete]) }
  end

  context 'with 19 players of 20' do
    let(:ids) { players.first(19).map(&:id) }

    it { expect(errors).to eq([:incomplete]) }
  end

  context 'with a blank id' do
    let(:ids) { players.first(19).map(&:id) << '' }

    it { expect(errors).to eq([:incomplete]) }
  end

  context 'with an unknown id' do
    let(:ids) { players.first(19).map(&:id) << 0 }

    it { expect(errors).to eq([:incomplete]) }
  end

  context 'with the same id twice' do
    let(:ids) { players.first(19).map(&:id) << players.first.id }

    it { expect(errors).to eq([:duplicates]) }
  end

  context 'with a player of another team' do
    let(:ids) { players.first(19).map(&:id) << create(:player, :with_team).id }

    it { expect(errors).to eq([:outside_pool]) }
  end

  context 'with a fanta tour' do
    let(:tournament) { create(:fanta_tournament) }
    let(:tour) { create(:set_lineup_tour, tournament_round: create(:tournament_round, tournament: tournament)) }
    let(:players) { create_list(:player, 2, club: create(:club)) }
    let(:count) { 2 }

    before { create(:tournament_match, tournament_round: tour.tournament_round, host_club: players.first.club) }

    context 'with a team player outside the round' do
      let(:outsider) { create(:player, club: create(:club)) }
      let(:ids) { [players.first.id, outsider.id] }

      before { team.players << outsider }

      it { expect(errors).to eq([:outside_pool]) }
    end

    context 'with a round player who is not in the team' do
      let(:ids) { [players.first.id, create(:player, club: players.first.club).id] }

      it { expect(errors).to eq([]) }
    end
  end

  context 'with a national tour' do
    let(:national_teams) { create_list(:national_team, 4) }
    let(:players) { squad.map { |index| create(:player, national_team: national_teams[index]) } }
    let(:count) { squad.size }

    # two national matches: at least 4 national teams, at most 4 players of one
    before { create_list(:national_match, 2, tournament_round: tour.tournament_round) }

    context 'with too many players of one country' do
      let(:squad) { [0, 0, 0, 0, 0, 1, 2, 3] }

      it { expect(errors).to eq([:national_limits]) }
    end

    context 'with too few national teams' do
      let(:squad) { [0, 0, 1, 1, 2, 2] }

      it { expect(errors).to eq([:national_limits]) }
    end

    context 'with the same id twice' do
      let(:squad) { [0, 1, 2, 3] }
      let(:ids) { players.map(&:id) << players.first.id }
      let(:count) { 5 }

      it { expect(errors).to eq([:duplicates]) }
    end
  end
end
