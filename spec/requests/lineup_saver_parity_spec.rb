RSpec.describe 'Lineups saved from a draft and from the site' do
  let(:user) { create(:user) }
  let(:team) { create(:team, user: user, league: create(:active_league)) }
  let(:tour) { create(:set_lineup_tour, league: team.league) }
  let(:team_module) { TeamModule.find_by(name: '3-4-3') }
  let(:players) do
    positions = %i[por dc dc dc e e m c w_a w_a pc por] + ([:c] * 8)

    positions.map { |position| create(:player, :"with_pos_#{position}").tap { |player| team.players << player } }
  end

  def form_rows
    players.each_with_index.to_h do |player, index|
      slot = team_module.slots[index]

      [index.to_s, { round_player_id: player.id, real_position: slot&.position }.compact]
    end
  end

  def post_to_site
    sign_in user
    post team_lineups_path(team), params: {
      lineup: { team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: form_rows }
    }
  end

  def save_draft
    attributes = { team_id: team.id, tour_id: tour.id, module_name: '3-4-3',
                   main: players.first(11).map(&:id), bench: players.drop(11).map(&:id) }

    Lineups::Saver.call(user, attributes, Lineups::Draft.new(user, **attributes).code)
  end

  def saved_lineup
    Lineup.find_by!(team: team, tour: tour)
  end

  def saved_pairs
    saved_lineup.match_players.order(:id).map { |mp| [mp.real_position, mp.round_player_id] }
  end

  def pairs_from_site
    post_to_site
    saved_pairs.tap { saved_lineup.destroy }
  end

  it 'stores the same rows in the same order', :aggregate_failures do
    from_site = pairs_from_site
    save_draft

    expect(from_site.size).to eq(20)
    expect(saved_pairs).to eq(from_site)
  end
end
