RSpec.describe 'Lineups' do
  let(:lineup) { create(:lineup) }

  def squad_attrs(count)
    create_list(:player, count).each_with_index.to_h { |player, i| [i.to_s, { round_player_id: player.id }] }
  end

  def players_attrs(players)
    players.each_with_index.to_h { |player, i| [i.to_s, { round_player_id: player.id }] }
  end

  def fanta_set_lineup_tour(**attrs)
    create(:set_lineup_tour, tournament_round: create(:tournament_round, tournament: create(:fanta_tournament)), **attrs)
  end

  describe 'GET #show' do
    context 'when user is logged out' do
      let(:tour) { create(:set_lineup_tour) }
      let(:team) { create(:team, :with_user) }
      let(:lineup) { create(:lineup, tour: tour, team: team) }

      before do
        get team_lineup_path(team, lineup)
      end

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in and tour is not deadlined' do
      let(:team) { create(:team, :with_user) }

      login_user
      before do
        get team_lineup_path(team, lineup)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }
      it { expect(response).to have_http_status(:ok) }
      it { expect(assigns(:lineup)).not_to be_nil }
    end

    context 'with own team when user is logged in' do
      let(:tour) { create(:set_lineup_tour) }

      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        sign_in logged_user
        lineup = create(:lineup, tour: tour, team: team)

        get team_lineup_path(team, lineup)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }
      it { expect(response).to have_http_status(:ok) }
      it { expect(assigns(:lineup)).not_to be_nil }
    end
  end

  describe 'GET #new' do
    let(:team) { create(:team, :with_user) }
    let(:tour) { create(:set_lineup_tour) }

    before do
      get new_team_lineup_path(team, tour_id: tour.id)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in' do
      login_user
      before do
        get new_team_lineup_path(team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team when lineup already exist' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        sign_in logged_user
        create(:lineup, tour: tour, team: team)
        get new_team_lineup_path(team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team when not set_lineup tour' do
      let(:tour) { create(:tour) }

      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        sign_in logged_user
        get new_team_lineup_path(team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team when user is logged in' do
      before do
        logged_user = create(:user)
        team = create(:team, user: logged_user)
        sign_in logged_user
        get new_team_lineup_path(team, tour_id: tour.id)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:new) }
      it { expect(response).to have_http_status(:ok) }
      it { expect(assigns(:modules)).not_to be_nil }
      it { expect(assigns(:lineup)).not_to be_nil }
    end

    context 'with a mantra tour (candidates are lazy-loaded, not inlined)' do
      let(:mantra_tour) do
        create(:set_lineup_tour, tournament_round: create(:tournament_round, tournament: create(:tournament)))
      end
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let(:squad_player) { create(:player, :with_pos_pc, club: create(:club)) }

      before do
        create(:player_team, team: team, player: squad_player)
        sign_in logged_user
        get new_team_lineup_path(team, tour_id: mantra_tour.id)
      end

      it 'marks slots for lazy candidate loading' do
        expect(response.body).to include('data-lazy-team')
      end

      it 'does not inline the squad players into the page' do
        expect(response.body).not_to include("player#{squad_player.id}")
      end

      it 'gives a main slot its position field' do
        expect(response.body).to include('id="real-position-10"')
      end

      # markPicked paints a card green or yellow by asking which kind of slot holds the player,
      # and the position field being main-only is the whole of that test.
      it 'leaves the bench slots without one' do
        expect(response.body).not_to include('id="real-position-11"')
      end
    end

    context 'with a fanta tour (candidates are built client-side)' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:fanta_tour) { fanta_set_lineup_tour(league: team.league) }

      before do
        sign_in logged_user
        get new_team_lineup_path(team, tour_id: fanta_tour.id)
      end

      it { expect(response).to be_successful }

      # markPicked is shared with the mantra branch and leans on the same main-only field
      it 'gives a main slot its position field' do
        expect(response.body).to include('id="real-position-10"')
      end

      it 'leaves the bench slots without one' do
        expect(response.body).not_to include('id="real-position-11"')
      end
    end
  end

  describe 'POST #create' do
    let(:team) { create(:team, :with_user) }
    let(:tour) { create(:set_lineup_tour) }
    let!(:team_module) { TeamModule.first || create(:team_module) }
    let(:params) do
      {
        lineup: { team_module_id: team_module.id, tour_id: tour.id }
      }
    end

    before do
      post team_lineups_path(team, params)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in' do
      login_user
      before do
        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team when lineup already exist' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }

      before do
        create(:lineup, tour: tour, team: team)
        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team and a full valid mantra squad when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, :with_20_players, user: logged_user) }
      let(:params) do
        { lineup: { team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: players_attrs(team.players) } }
      end

      before do
        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when a mantra player is not in the team' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, :with_20_players, user: logged_user) }
      let(:params) do
        attrs = players_attrs(team.players)
        attrs['19'] = { round_player_id: create(:player).id }
        { lineup: { team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: attrs } }
      end

      before do
        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it 'does not create a lineup' do
        expect(Lineup.count).to eq(0)
      end
    end

    context 'with own team and an incomplete mantra squad when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let(:params) do
        { lineup: { team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: squad_attrs(11) } }
      end

      before do
        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it 'bounces back to the form without creating a lineup' do
        expect(response).to redirect_to(new_team_lineup_path(team, team_module_id: team_module.id, tour_id: tour.id))
      end

      it 'does not create a lineup' do
        expect(Lineup.count).to eq(0)
      end

      it 'shows the validation message on the form' do
        follow_redirect!
        expect(response.body).to include(I18n.t('lineups.invalid_squad'))
      end
    end

    context 'with own team and invalid params when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let(:lineup) { create(:lineup, tour: tour) }

      before do
        allow(Lineup).to receive(:new).and_return(lineup)
        allow(lineup).to receive(:save).and_return(false)

        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(new_team_lineup_path(team, team_module_id: lineup.team_module_id, tour_id: lineup.tour_id)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when national tour and duplicated players and user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:tour) { create(:set_lineup_tour, league: team.league) }

      before do
        create(:national_match, tournament_round: tour.tournament_round)
        round_player1 = create(:round_player, player: create(:player, :with_national_team))
        params = {
          lineup: {
            team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: {
              '0' => { round_player_id: round_player1.player_id },
              '1' => { round_player_id: round_player1.player_id }
            }
          }
        }

        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(new_team_lineup_path(team, team_module_id: lineup.team_module_id, tour_id: tour.id)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when national tour and not enough national teams used and user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:tour) { create(:set_lineup_tour, league: team.league) }

      before do
        create(:national_match, tournament_round: tour.tournament_round)
        round_player1 = create(:round_player, player: create(:player, :with_national_team))
        params = {
          lineup: {
            team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: {
              '0' => { round_player_id: round_player1.player_id }
            }
          }
        }

        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(new_team_lineup_path(team, team_module_id: lineup.team_module_id, tour_id: tour.id)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when national tour and used too much players from one team and user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:tour) { create(:set_lineup_tour, league: team.league) }

      before do
        create(:national_match, tournament_round: tour.tournament_round)
        rp = create(:round_player, player: create(:player, :with_national_team))
        params = {
          lineup: {
            team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: {
              '0' => { round_player_id: create(:round_player, player: create(:player, :with_national_team)).player_id },
              '1' => { round_player_id: rp.player_id },
              '2' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '3' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '4' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '5' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '6' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '7' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '8' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '9' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id },
              '10' => { round_player_id: create(:round_player, player: create(:player, national_team: rp.player.national_team)).player_id }
            }
          }
        }

        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(new_team_lineup_path(team, team_module_id: lineup.team_module_id, tour_id: tour.id)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when national tour and a full valid squad and user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:tour) { fanta_set_lineup_tour(league: team.league) }
      let(:players) do
        create_list(:player, 8, national_team: create(:national_team)) +
          create_list(:player, 8, national_team: create(:national_team))
      end
      let(:params) do
        { lineup: { team_module_id: team_module.id, tour_id: tour.id, match_players_attributes: players_attrs(players) } }
      end

      before do
        national_teams = players.map(&:national_team).uniq
        create(:national_match, tournament_round: tour.tournament_round,
                                host_team: national_teams.first, guest_team: national_teams.second)
        sign_in logged_user

        post team_lineups_path(team, params)
      end

      it { expect(response).to redirect_to(team_lineup_path(team, Lineup.last)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when a fanta player is not in the round clubs' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:tour) { fanta_set_lineup_tour(league: team.league) }

      before do
        club_one = create(:club)
        club_two = create(:club)
        create(:tournament_match, tournament_round: tour.tournament_round, host_club: club_one, guest_club: club_two)
        outsider = create(:player, club: create(:club))
        players = create_list(:player, 8, club: club_one) + create_list(:player, 7, club: club_two) + [outsider]
        sign_in logged_user

        post team_lineups_path(team, lineup: { team_module_id: team_module.id, tour_id: tour.id,
                                               match_players_attributes: players_attrs(players) })
      end

      it 'does not create a lineup' do
        expect(Lineup.count).to eq(0)
      end
    end
  end

  describe 'GET #edit' do
    before do
      get edit_team_lineup_path(lineup.team, lineup)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team and set_lineup tour when user is logged in' do
      let(:tour) { create(:set_lineup_tour) }
      let(:lineup) { create(:lineup, tour: tour) }

      login_user
      before do
        create(:match, tour: tour, host: lineup.team)
        get edit_team_lineup_path(lineup.team, lineup)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team and not set_lineup tour when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:lineup) { create(:lineup, team: create(:team, user: logged_user)) }

      before do
        sign_in logged_user
        create(:match, tour: lineup.tour, host: lineup.team)
        get edit_team_lineup_path(lineup.team, lineup)
      end

      it { expect(response).to redirect_to(tour_path(lineup.tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:lineup) { create(:lineup, team: create(:team, user: logged_user), tour: create(:set_lineup_tour)) }

      before do
        sign_in logged_user
        create(:match, tour: lineup.tour, host: lineup.team)
        get edit_team_lineup_path(lineup.team, lineup)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:edit) }
      it { expect(response).to have_http_status(:ok) }
      it { expect(assigns(:lineup)).not_to be_nil }
    end
  end

  describe 'PUT #update from a form opened before the chat replaced the lineup' do
    let(:logged_user) { create(:user) }
    let(:team) { create(:team, user: logged_user, league: create(:active_league)) }
    let(:tour) { create(:set_lineup_tour, league: team.league) }
    let(:starters) { %i[por dc dc dc e e m c w_a w_a pc].map { |position| squad_player(position) } }
    let(:reserves) { [squad_player(:por), *Array.new(8) { squad_player(:c) }] }
    let(:lineup) { save_from_chat(reserves) }

    def squad_player(position)
      create(:player, :"with_pos_#{position}").tap { |player| team.players << player }
    end

    def save_from_chat(bench)
      attributes = { team_id: team.id, tour_id: tour.id, module_name: '3-4-3', main: starters.map(&:id), bench: bench.map(&:id) }
      Lineups::Saver.call(logged_user, attributes, Lineups::Draft.new(logged_user, **attributes).code).lineup
    end

    def form_attributes
      get edit_team_lineup_path(team, lineup, team_module_id: lineup.team_module_id)
      ids = response.parsed_body.css('input[name$="[id]"][name*="match_players_attributes"]').pluck('value')

      ids.map.with_index { |id, i| [i.to_s, { id: id, round_player_id: (starters + reserves)[i].id }] }.to_h
    end

    def rows
      MatchPlayer.where(lineup_id: lineup.id).order(:id).map { |mp| [mp.id, mp.round_player.player_id] }
    end

    def submit(attributes)
      put team_lineup_path(team, lineup), params: { lineup: { match_players_attributes: attributes } }
    end

    before do
      create(:match, tour: tour, host: team)
      sign_in logged_user
    end

    context 'with the row ids of the replaced lineup' do
      # the form is read first, then the chat replaces the lineup, then the form is sent
      let!(:replaced) do
        stale_attributes = form_attributes
        save_from_chat(reserves.reverse)
        snapshot = [lineup.reload.attributes, rows]
        submit(stale_attributes)
        snapshot
      end

      it 'returns to the edit page and saves nothing', :aggregate_failures do
        expect(response).to redirect_to(edit_team_lineup_path(team, lineup, team_module_id: lineup.team_module_id))
        expect(flash[:alert]).to eq(I18n.t('lineups.stale_form'))
        expect([lineup.reload.attributes, rows]).to eq(replaced)
      end

      it 'shows the message on the edit page' do
        follow_redirect!

        expect(response.parsed_body.css('.lineup-flash-alert').text.strip).to eq(I18n.t('lineups.stale_form'))
      end
    end

    context 'with the current row ids' do
      it 'saves the lineup', :aggregate_failures do
        attributes = form_attributes

        expect(attributes.size).to eq(20)
        expect { submit(attributes) }.to(change { lineup.reload.last_edited_at })
        expect(response).to redirect_to(tour_path(tour))
      end
    end
  end

  describe 'PUT/PATCH #update' do
    let(:logged_user) { create(:user) }

    let(:lineup) do
      create(:lineup, :with_match_players,
             team: create(:team, user: logged_user),
             tour: create(:set_lineup_tour))
    end

    let(:match_players_attributes) do
      {
        '0': { real_position: 'Por', round_player_id: lineup.match_players[0].player.id, id: lineup.match_players[0].id },
        '1': { real_position: 'Dc', round_player_id: lineup.match_players[1].player.id, id: lineup.match_players[1].id },
        '2': { real_position: 'Dc', round_player_id: lineup.match_players[2].player.id, id: lineup.match_players[2].id },
        '3': { real_position: 'Dc', round_player_id: lineup.match_players[3].player.id, id: lineup.match_players[3].id },
        '4': { real_position: 'E', round_player_id: lineup.match_players[4].player.id, id: lineup.match_players[4].id },
        '5': { real_position: 'E', round_player_id: lineup.match_players[5].player.id, id: lineup.match_players[5].id },
        '6': { real_position: 'M/C', round_player_id: lineup.match_players[6].player.id, id: lineup.match_players[6].id },
        '7': { real_position: 'C', round_player_id: lineup.match_players[7].player.id, id: lineup.match_players[7].id },
        '8': { real_position: 'W/A', round_player_id: lineup.match_players[8].player.id, id: lineup.match_players[8].id },
        '9': { real_position: 'W/A', round_player_id: lineup.match_players[9].player.id, id: lineup.match_players[9].id },
        '10': { real_position: 'A/Pc', round_player_id: lineup.match_players[10].player.id, id: lineup.match_players[10].id },
        '11': { round_player_id: lineup.match_players[11].player.id, id: lineup.match_players[11].id },
        '12': { round_player_id: lineup.match_players[12].player.id, id: lineup.match_players[12].id },
        '13': { round_player_id: lineup.match_players[13].player.id, id: lineup.match_players[13].id },
        '14': { round_player_id: lineup.match_players[14].player.id, id: lineup.match_players[14].id },
        '15': { round_player_id: lineup.match_players[15].player.id, id: lineup.match_players[15].id },
        '16': { round_player_id: lineup.match_players[16].player.id, id: lineup.match_players[16].id },
        '17': { round_player_id: lineup.match_players[17].player.id, id: lineup.match_players[17].id }
      }
    end

    let(:params) do
      {
        lineup: {
          match_players_attributes: match_players_attributes
        }
      }
    end

    before do
      put team_lineup_path(lineup.team, lineup, params)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in' do
      login_user
      before do
        create(:match, tour: lineup.tour, host: lineup.team)
        put team_lineup_path(lineup.team, lineup, params)
      end

      it { expect(response).to redirect_to(tour_path(lineup.tour)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team and without match_players params when user is logged in' do
      let(:lineup) { create(:lineup, team: create(:team, user: logged_user), tour: create(:set_lineup_tour)) }
      let(:match_players_attributes) { nil }

      before do
        sign_in logged_user
        create(:match, tour: lineup.tour, host: lineup.team)
        put team_lineup_path(lineup.team, lineup, params)
      end

      it { expect(response).to redirect_to(edit_team_lineup_path(lineup.team, lineup)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team and duplicated players when user is logged in' do
      let(:match_players_attributes) do
        {
          '0': { real_position: 'Por', round_player_id: lineup.match_players[0].player.id, id: lineup.match_players[0].id },
          '1': { real_position: 'Dc', round_player_id: lineup.match_players[1].player.id, id: lineup.match_players[1].id },
          '2': { real_position: 'Dc', round_player_id: lineup.match_players[1].player.id, id: lineup.match_players[1].id },
          '3': { real_position: 'Dc', round_player_id: lineup.match_players[3].player.id, id: lineup.match_players[3].id },
          '4': { real_position: 'E', round_player_id: lineup.match_players[4].player.id, id: lineup.match_players[4].id },
          '5': { real_position: 'E', round_player_id: lineup.match_players[5].player.id, id: lineup.match_players[5].id },
          '6': { real_position: 'M/C', round_player_id: lineup.match_players[6].player.id, id: lineup.match_players[6].id },
          '7': { real_position: 'C', round_player_id: lineup.match_players[7].player.id, id: lineup.match_players[7].id },
          '8': { real_position: 'W/A', round_player_id: lineup.match_players[8].player.id, id: lineup.match_players[8].id },
          '9': { real_position: 'W/A', round_player_id: lineup.match_players[9].player.id, id: lineup.match_players[9].id },
          '10': { real_position: 'A/Pc', round_player_id: lineup.match_players[10].player.id, id: lineup.match_players[10].id },
          '11': { round_player_id: lineup.match_players[11].player.id, id: lineup.match_players[11].id },
          '12': { round_player_id: lineup.match_players[12].player.id, id: lineup.match_players[12].id },
          '13': { round_player_id: lineup.match_players[13].player.id, id: lineup.match_players[13].id },
          '14': { round_player_id: lineup.match_players[14].player.id, id: lineup.match_players[14].id },
          '15': { round_player_id: lineup.match_players[15].player.id, id: lineup.match_players[15].id },
          '16': { round_player_id: lineup.match_players[16].player.id, id: lineup.match_players[16].id },
          '17': { round_player_id: lineup.match_players[17].player.id, id: lineup.match_players[17].id }
        }
      end

      before do
        sign_in logged_user
        create(:match, tour: lineup.tour, host: lineup.team)
        put team_lineup_path(lineup.team, lineup, params)
      end

      it { expect(response).to redirect_to(edit_team_lineup_path(lineup.team, lineup)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team and a full valid squad when user is logged in' do
      let(:team) { create(:team, :with_20_players, user: logged_user) }
      let(:lineup) { create(:lineup, team: team, tour: create(:set_lineup_tour)) }
      let(:match_players_attributes) { players_attrs(team.players) }

      before do
        sign_in logged_user
        create(:match, tour: lineup.tour, host: lineup.team)
        put team_lineup_path(lineup.team, lineup, params)
      end

      it { expect(response).to redirect_to(tour_path(lineup.tour)) }
      it { expect(response).to have_http_status(:found) }
    end
  end

  describe 'POST #fanta_copy' do
    # Copying needs two fanta leagues of the same tournament, sharing a round, with the same manager
    # in both. Each side is built by one helper so the group keeps its memoized helpers in check.
    let(:user) { create(:user) }
    let(:tournament_round) { create(:tournament_round, tournament: create(:fanta_tournament)) }
    let(:source) { fanta_side }
    let(:target) { fanta_side }
    let(:fanta_lineup) { create(:lineup, :with_fanta_score_five, team: source[:team], tour: source[:tour]) }

    before { fanta_lineup && target[:tour] }

    context 'when user is logged out' do
      before { post fanta_copy_team_lineup_path(source[:team], fanta_lineup) }

      it { expect(response).to redirect_to('/users/sign_in') }
    end

    context 'when user is logged in as team owner' do
      before do
        sign_in user
        post fanta_copy_team_lineup_path(source[:team], fanta_lineup)
      end

      it { expect(response).to redirect_to(team_lineup_path(source[:team], fanta_lineup)) }
      it { expect(response).to have_http_status(:found) }

      it 'copies lineup to other fanta leagues' do
        expect(target[:tour].lineups.count).to eq(1)
      end
    end

    context 'when user is logged in as foreign user' do
      before do
        sign_in create(:user)
        post fanta_copy_team_lineup_path(source[:team], fanta_lineup)
      end

      it 'does not copy lineup' do
        expect(target[:tour].lineups.count).to eq(0)
      end
    end

    def fanta_side
      league = create(:active_league, tournament: tournament_round.tournament)

      { league: league,
        team: create(:team, user: user, league: league),
        tour: create(:set_lineup_tour, league: league, tournament_round: tournament_round) }
    end
  end

  describe 'GET #clone' do
    let(:lineup) { create(:lineup, :with_match_players) }
    let(:tour) { create(:tour, league: lineup.tour.league) }

    before do
      get clone_team_lineups_path(lineup.team, tour_id: tour.id)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in' do
      login_user
      before do
        get clone_team_lineups_path(lineup.team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
      it { expect(tour.lineups).to eq([]) }
    end

    context 'with self team without previous lineup when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:tour) { create(:tour) }
      let(:team) { create(:team, user: logged_user, league: tour.league) }

      before do
        sign_in logged_user
        get clone_team_lineups_path(team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
      it { expect(tour.lineups).to eq([]) }
    end

    context 'with self team with already existed lineup for tour when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:tour) { create(:tour) }
      let(:team) { create(:team, user: logged_user, league: tour.league) }
      let(:lineup) { create(:lineup, :with_match_players, team: team, tour: tour) }

      before do
        sign_in logged_user
        get clone_team_lineups_path(team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
      it { expect(tour.lineups).to eq([lineup]) }
    end

    context 'with self team without existed lineup for tour when user is logged in' do
      let(:logged_user) { create(:user, team_ids: lineup.team.id) }

      before do
        sign_in logged_user
        get clone_team_lineups_path(lineup.team, tour_id: tour.id)
      end

      it { expect(response).to redirect_to(tour_path(tour)) }
      it { expect(response).to have_http_status(:found) }
      it { expect(tour.lineups.count).to eq(1) }

      it 'calls Cloner service' do
        cloner = instance_double(Lineups::Cloner)
        allow(Lineups::Cloner).to receive(:new).and_return(cloner)
        allow(cloner).to receive(:call).and_return('lineup')

        get clone_team_lineups_path(lineup.team, tour_id: tour.id)

        expect(response).to redirect_to(tour_path(tour))
      end
    end
  end

  # A rejected save is a bare redirect with no flash and the same status as a successful one, so the
  # log line is the only way to tell a user who lost a lineup to the deadline from one who saved it.
  describe 'rejection logging' do
    let(:logged_user) { create(:user) }
    let(:team) { create(:team, user: logged_user) }
    let!(:team_module) { TeamModule.first || create(:team_module) }
    let(:params) { { lineup: { team_module_id: team_module.id, tour_id: tour.id } } }

    before do
      allow(Rails.logger).to receive(:warn)
      sign_in logged_user
    end

    context 'when the tour is no longer open for lineups' do
      let(:tour) { create(:locked_tour) }

      it 'says the deadline closed it' do
        post team_lineups_path(team, params)

        expect(Rails.logger).to have_received(:warn)
          .with(/\[rejected\] action=lineups#create reason=tour_closed/)
      end

      it 'carries the team and the tour' do
        post team_lineups_path(team, params)

        expect(Rails.logger).to have_received(:warn).with(/team=#{team.id} tour=#{tour.id}/)
      end
    end

    context 'when a lineup for the tour already exists' do
      let(:tour) { create(:set_lineup_tour) }

      it 'separates that from a missed deadline' do
        create(:lineup, tour: tour, team: team)

        post team_lineups_path(team, params)

        expect(Rails.logger).to have_received(:warn).with(/reason=lineup_exists/)
      end
    end

    context 'when the team belongs to someone else' do
      let(:tour) { create(:set_lineup_tour) }
      let(:team) { create(:team, :with_user) }

      it 'is reported as a foreign team, not a deadline' do
        post team_lineups_path(team, params)

        expect(Rails.logger).to have_received(:warn).with(/reason=foreign_team/)
      end
    end

    context 'when the tour is open and the squad is valid' do
      let(:tour) { create(:set_lineup_tour) }
      let(:team) { create(:team, :with_20_players, user: logged_user) }
      let(:params) do
        { lineup: { team_module_id: team_module.id, tour_id: tour.id,
                    match_players_attributes: players_attrs(team.players) } }
      end

      it 'logs nothing' do
        post team_lineups_path(team, params)

        expect(Rails.logger).not_to have_received(:warn).with(/\[rejected\]/)
      end
    end
  end
end
