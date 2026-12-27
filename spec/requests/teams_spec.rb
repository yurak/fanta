RSpec.describe 'Teams' do
  let(:team) { create(:team) }

  describe 'GET #show' do
    let(:team) { create(:team, :with_league_matches) }

    context 'when user is logged out' do
      before do
        get team_path(team)
      end

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in' do
      login_user
      before do
        get team_path(team)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }
      it { expect(response).to have_http_status(:ok) }
    end

    context 'when team has no league' do
      login_user
      let(:team) { create(:team, league: nil) }

      before do
        get team_path(team)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:show) }
    end

    context 'with a season picked for the transfers tab' do
      login_user

      let(:other_league) { create(:league) }

      before do
        create(:transfer, team: team, league: team.league)
        create(:transfer, team: team, league: other_league)
      end

      it 'renders the picked season' do
        get team_path(team, transfers_league: other_league.id)

        expect(response).to be_successful
      end

      it 'breaks the list into auctions' do
        auction = create(:auction, league: team.league, number: 3)
        create(:transfer, team: team, league: team.league, auction: auction)

        get team_path(team)

        expect(response.body).to include(I18n.t('teams.auction_number', number: 3))
      end

      it 'offers the seasons the team played in' do
        get team_path(team)

        expect(response.body).to include('team-transfers-season-select')
      end

      # A hand-typed id must not open a league this team never played in.
      it 'falls back to the current league for a league of another team' do
        stranger = create(:league)

        get team_path(team, transfers_league: stranger.id)

        expect(response).to be_successful
      end

      it 'survives a nonsense value' do
        get team_path(team, transfers_league: 'nope')

        expect(response).to be_successful
      end
    end

    describe 'the assistant tab' do
      let(:admin) { create(:admin, locale: :en, time_zone: 'Kyiv') }
      let(:team) { create(:team, user: admin) }
      let(:tour) { create(:set_lineup_tour, league: team.league, number: 17) }

      before do
        travel_to Time.utc(2026, 12, 27, 12)
        tour
      end

      def page
        response.parsed_body
      end

      def tab
        page.at_css('.team-assistant')
      end

      def availability
        tab.at_css('.assistant-availability').text.squish
      end

      def copy(key, **)
        I18n.t("teams.assistant.#{key}", locale: :en, **)
      end

      def absent_player(first_name, name, **attributes)
        player = create(:player, first_name: first_name, name: name, tm_price: 1_000_000)
        create(:player_team, team: team, player: player)
        create(:player_absence, player: player, **attributes)
        player
      end

      def ask(question, **)
        create(:assistant_question, team: team, tour: tour, question: question, status: :answered, reply: 'Yes', **)
      end

      def open_page
        sign_in admin
        get team_path(team)
      end

      def queries_to(table, &)
        queries = []
        counter = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("FROM \"#{table}\"") }
        ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
        queries
      end

      it 'is there for an admin on his own team' do
        open_page

        expect(page.at_css('#assistant').text.strip).to eq(copy('tab'))
      end

      it 'names the tour the advice is for' do
        open_page

        expect(tab.text).to include(copy('tour', number: 17))
      end

      it 'is hidden from another admin' do
        sign_in create(:admin)
        get team_path(team)

        expect(page.at_css('#assistant, .team-assistant')).to be_nil
      end

      it 'does not load absences where it is hidden' do
        absent_player('Darwin', 'Nunez')
        sign_in create(:user)

        expect(queries_to('player_absences') { get team_path(team) }).to be_empty
      end

      context 'without a league' do
        let(:team) { create(:team, user: admin, league: nil) }
        let(:tour) { nil }

        it 'is absent' do
          open_page

          expect(page.at_css('#assistant, .team-assistant')).to be_nil
        end
      end

      it 'lists an absentee with the kind and the expected return' do
        absent_player('Darwin', 'Nunez', kind: :suspension, expected_return: 'Early January 2027')
        open_page

        expect(tab.at_css('.assistant-absentee').text.squish)
          .to eq("Darwin Nunez #{copy('absence.suspension')} Early January 2027")
      end

      it 'lists a suspension without a return date' do
        absent_player('Darwin', 'Nunez', kind: :suspension, expected_return: '')
        open_page

        expect(tab.at_css('.assistant-absentee').text.squish).to eq("Darwin Nunez #{copy('absence.suspension')}")
      end

      it 'leaves absences in other tournaments out' do
        absent_player('Darwin', 'Nunez', tournament: create(:tournament))
        open_page

        expect(tab.at_css('.assistant-absentee')).to be_nil
      end

      it 'leaves outdated absences out' do
        absent_player('Darwin', 'Nunez', updated_at: 4.days.ago)
        open_page

        expect(tab.at_css('.assistant-absentee')).to be_nil
      end

      it 'loads the absences of the whole squad at once' do
        3.times { |i| absent_player('Darwin', "Nunez#{i}") }

        expect(queries_to('player_absences') { open_page }.size).to eq(1)
      end

      describe 'availability' do
        let(:player) { create(:player, tm_price: 1_000_000) }
        let(:checked_at) { Time.utc(2026, 12, 27, 9) }

        before do
          create(:player_team, team: team, player: player)
          create(:tournament_match, tournament_round: tour.tournament_round, host_club: player.club,
                                    page_url: '/matches/x', absences_checked_at: checked_at)
        end

        it 'says everybody is available, and when that was checked' do
          open_page

          expect(availability).to eq("#{copy('all_available')} #{copy('checked_at', time: '27.12 11:00')}")
        end

        # absences older than that are ignored, so an empty list proves nothing
        context 'with an outdated check' do
          let(:checked_at) { 4.days.ago }

          it 'does not promise availability' do
            open_page

            expect(availability).to eq(copy('checked_at', time: '23.12 14:00'))
          end
        end

        context 'when FotMob refuses every request' do
          let(:checked_at) { nil }

          before do
            allow(RestClient::Request).to receive(:execute).and_raise(RestClient::Forbidden)
            Tours::ScheduleRefresher.call(tour.tournament_round)
          end

          it 'does not promise availability' do
            open_page

            expect(availability).to eq(copy('not_checked'))
          end
        end
      end

      it 'shows the last five questions of the tour, newest first' do
        6.times { |i| ask("Question #{i}") }
        ask('Another tour', tour: create(:closed_tour, league: team.league))
        open_page

        expect(tab.css('.assistant-question-text').map(&:text)).to eq(5.downto(1).map { |i| "Question #{i}" })
      end

      it 'loads the lineup players of all questions at once' do
        3.times do |i|
          ask("Question #{i}", lineup: [{ slot: 1, position: 'Por', player_id: create(:player).id, malus: 0.0 }])
        end

        expect(queries_to('players') { open_page }.size).to eq(1)
      end
    end
  end

  describe 'POST #create' do
    let(:human_name) { 'Forza' }
    let(:logo_url) { 'forza.png' }
    let(:params) do
      {
        team: {
          human_name: human_name,
          logo_url: logo_url
        }
      }
    end

    context 'when user is logged out' do
      before do
        post teams_path(params)
      end

      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'when user is logged in without tournament_id' do
      let(:logged_user) { create(:user, status: 'configured') }
      let(:human_name) { '' }

      before do
        sign_in logged_user
        post teams_path(params)
      end

      context 'with invalid params' do
        it { expect(response).to redirect_to(joins_path) }
        it { expect(response).to have_http_status(:found) }
      end
    end

    context 'when user joins via the new flow (tournament_id present)' do
      let(:tournament) { create(:tournament) }
      let(:logged_user) { create(:user, status: :configured) }
      let(:join_params) do
        {
          team: {
            human_name: 'Forza',
            logo_url: 'forza.png',
            code: 'FRZ',
            tournament_id: tournament.id
          }
        }
      end

      before do
        sign_in logged_user
        post teams_path(join_params)
      end

      it 'creates the team' do
        expect(Team.last.human_name).to eq('Forza')
      end

      it 'uses the user-provided code' do
        expect(Team.last.code).to eq('FRZ')
      end

      it 'creates an initial Join record' do
        expect(Join.last).to have_attributes(
          user: logged_user,
          tournament: tournament,
          status: 'initial'
        )
      end

      it 'creates a draft AuctionBid without auction_round' do
        expect(AuctionBid.last).to have_attributes(
          team: Team.last,
          auction_round: nil
        )
      end

      it 'redirects to the auction bid page' do
        expect(response).to redirect_to(auction_bid_path(AuctionBid.last))
      end

      context 'when the tournament carries a slug suffix' do
        let(:tournament) { create(:tournament, slug_suffix: 'ua') }

        it 'ends the slug with that suffix rather than a team id' do
          expect(Team.last.name).to eq("forza_#{logged_user.id}_ua")
        end
      end

      context 'when the tournament has no slug suffix' do
        let(:tournament) { create(:tournament, slug_suffix: '') }

        it 'falls back to the old id-based slug' do
          expect(Team.last.name).to match(/\Aforza_#{logged_user.id}_\d+\z/)
        end
      end
    end

    context 'when user joins with blank team_id (new team, submitted from form)' do
      let(:tournament) { create(:tournament) }
      let(:logged_user) { create(:user, status: :configured) }
      let(:join_params) do
        {
          team: {
            human_name: 'Forza',
            logo_url: 'forza.png',
            code: 'FRZ',
            tournament_id: tournament.id,
            team_id: ''
          }
        }
      end

      before do
        sign_in logged_user
        post teams_path(join_params)
      end

      it 'creates the team without raising UnknownAttributeError' do
        expect(Team.last.human_name).to eq('Forza')
      end

      it 'redirects to the auction bid page' do
        expect(response).to redirect_to(auction_bid_path(AuctionBid.last))
      end
    end

    context 'when the same existing team joins more than once' do
      let(:tournament) { create(:tournament) }
      let(:logged_user) { create(:user, status: :configured) }
      let(:existing_team) { create(:team, user: logged_user, league: nil) }

      before do
        params = { team: { tournament_id: tournament.id, team_id: existing_team.id } }
        sign_in logged_user
        post teams_path(params)
        post teams_path(params)
      end

      it 'reuses a single draft AuctionBid instead of creating duplicates' do
        expect(existing_team.auction_bids.where(auction_round: nil).count).to eq(1)
      end

      it 'does not duplicate the empty player_bids' do
        expect(existing_team.auction_bids.where(auction_round: nil).first.player_bids.count).to eq(Team::JOIN_SLOTS)
      end
    end

    context 'when user tries to join a tournament they already applied to' do
      let(:tournament) { create(:tournament) }
      let(:logged_user) { create(:user, status: :configured) }
      let!(:existing_join) do
        create(:join, user: logged_user, tournament: tournament, team: create(:team), status: :pending)
      end

      before do
        sign_in logged_user
        post teams_path(team: { human_name: 'Forza', logo_url: 'forza.png', code: 'FRZ',
                                tournament_id: tournament.id })
      end

      it 'does not create a second Join record' do
        expect(Join.where(user: logged_user, tournament: tournament).count).to eq(1)
      end

      it 'does not create a second team' do
        expect(logged_user.teams).to be_empty
      end

      it 'redirects to the existing application' do
        expect(response).to redirect_to(auction_bid_path(existing_join.auction_bid))
      end
    end

    context 'when the same application is submitted twice' do
      let(:tournament) { create(:tournament) }
      let(:logged_user) { create(:user, status: :configured) }
      let(:join_params) do
        { team: { human_name: 'Forza', logo_url: 'forza.png', code: 'FRZ', tournament_id: tournament.id } }
      end

      before do
        sign_in logged_user
        2.times { post teams_path(join_params) }
      end

      it { expect(logged_user.teams.count).to eq(1) }
      it { expect(Join.where(user: logged_user, tournament: tournament).count).to eq(1) }
    end

    context 'when user re-applies with a team that already applied in a past season' do
      let(:tournament) { create(:tournament) }
      let(:logged_user) { create(:user, status: :configured) }
      let(:team) { create(:team, user: logged_user, tournament: tournament) }
      let!(:past_join) { create(:join, :approved, user: logged_user, tournament: tournament, team: team) }

      before do
        create(:season, start_year: 2030, end_year: 2031)
        sign_in logged_user
        post teams_path(team: { team_id: team.id, tournament_id: tournament.id })
      end

      it 'creates a join for the current season' do
        expect(Join.current_season.find_by(user: logged_user, tournament: tournament, team: team)).to be_initial
      end

      it 'gives the new join its own auction bid' do
        new_join = Join.current_season.find_by(user: logged_user, tournament: tournament, team: team)
        expect(new_join.auction_bid_id).not_to eq(past_join.auction_bid_id)
      end
    end
  end

  describe 'GET #edit' do
    before do
      get edit_team_path(team)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team) }

      before do
        sign_in logged_user
        get edit_team_path(team)
      end

      it { expect(response).to redirect_to(user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team when user is logged in' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }

      before do
        sign_in logged_user
        get edit_team_path(team)
      end

      it { expect(response).to be_successful }
      it { expect(response).to render_template(:edit) }
      it { expect(response).to have_http_status(:ok) }
      it { expect(assigns(:team)).not_to be_nil }
    end

    context 'with own logos in the picker modal' do
      let(:logged_user) { create(:user) }
      let(:team) { create(:team, user: logged_user) }
      let!(:approved_logo) { create(:user_logo, user: logged_user, status: :approved) }
      let!(:pending_logo) { create(:user_logo, user: logged_user, status: :pending) }

      before do
        sign_in logged_user
        get edit_team_path(team)
      end

      it 'renders the approved logo as selectable' do
        expect(response.body).to match(/logo-selectable[^>]*>\s*<img[^>]*#{Regexp.escape(approved_logo.url)}/)
      end

      it 'renders the pending logo as disabled' do
        expect(response.body).to match(/logo-modal-icon-disabled[^>]*>\s*<img[^>]*#{Regexp.escape(pending_logo.url)}/)
      end
    end
  end

  describe 'PUT/PATCH #update' do
    let(:logged_user) { create(:user) }
    let(:team) { create(:team, user: logged_user) }
    let(:human_name) { 'Forza' }
    let(:code) { 'FRZ' }
    let(:logo_url) { 'default_logo.png' }
    let(:params) do
      {
        team: {
          human_name: human_name,
          code: code,
          logo_url: logo_url
        }
      }
    end

    before do
      put team_path(team, params)
    end

    context 'when user is logged out' do
      it { expect(response).to redirect_to('/users/sign_in') }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with foreign team when user is logged in' do
      let(:team) { create(:team) }

      before do
        sign_in logged_user
        put team_path(team, params)
      end

      it { expect(response).to redirect_to(user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }
    end

    context 'with own team and invalid params when user is logged in' do
      let(:human_name) { 'Forza Milan! Forza Milan! Forza Milan! Forza Milan!' }

      before do
        sign_in logged_user
        put team_path(team, params)
      end

      it { expect(response).to render_template(:edit) }
      it { expect(response).to have_http_status(:ok) }

      it 'does not update team human_name' do
        expect(team.reload.human_name).to eq(team.human_name)
      end

      it 'does not update team logo_url' do
        expect(team.reload.logo_url).to eq(team.logo_url)
      end
    end

    context 'with own team and valid params when user is logged in' do
      before do
        sign_in logged_user
        put team_path(team, params)
      end

      it { expect(response).to redirect_to(user_path(logged_user)) }
      it { expect(response).to have_http_status(:found) }

      it 'updates team human_name' do
        expect(team.reload.human_name).to eq(human_name)
      end

      it 'updates team code' do
        expect(team.reload.code).to eq(code)
      end

      it 'updates team logo_url' do
        expect(team.reload.logo_url).to eq(logo_url)
      end
    end
  end
end
