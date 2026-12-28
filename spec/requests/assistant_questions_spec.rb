RSpec.describe 'AssistantQuestions' do
  let(:admin) { create(:admin, locale: :en) }
  let(:team) { create(:team, user: admin) }
  let!(:tour) { create(:set_lineup_tour, league: team.league) }

  # the default adapter would run the job and reach the real API
  around do |example|
    adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
    example.run
  ensure
    ActiveJob::Base.queue_adapter = adapter
  end

  describe 'POST #create' do
    subject(:ask) { post team_assistant_questions_path(team), params: { assistant_question: { question: text } } }

    let(:text) { 'Who should I field?' }

    shared_examples 'a refused question' do |reason|
      it 'creates nothing' do
        expect { ask }.not_to change(AssistantQuestion, :count)
      end

      it 'enqueues nothing' do
        expect { ask }.not_to have_enqueued_job
      end

      it 'keeps the text in the form' do
        ask
        follow_redirect!

        expect(response.parsed_body.at_css('.assistant-input').text.strip).to eq(text.strip.first(500))
      end

      it 'explains why on the tab' do
        ask
        follow_redirect!

        expect(response.body).to include(CGI.escapeHTML(I18n.t("teams.assistant.errors.#{reason}", locale: :en)))
      end
    end

    context 'when logged out' do
      it 'asks to sign in' do
        ask

        expect(response).to redirect_to('/users/sign_in')
      end
    end

    context 'when the owner is not an admin' do
      let(:admin) { create(:user) }

      before { sign_in admin }

      it 'returns to the team page' do
        ask

        expect(response).to redirect_to(team_path(team))
      end

      it 'creates nothing' do
        expect { ask }.not_to change(AssistantQuestion, :count)
      end
    end

    context 'when the team belongs to somebody else' do
      before { sign_in create(:admin) }

      it 'returns to the team page' do
        ask

        expect(response).to redirect_to(team_path(team))
      end

      it 'creates nothing' do
        expect { ask }.not_to change(AssistantQuestion, :count)
      end
    end

    context 'with an admin on his own team' do
      before { sign_in admin }

      it 'saves a pending question for the open tour' do
        ask

        expect(AssistantQuestion.last).to have_attributes(
          team: team, user: admin, tour: tour, question: text, status: 'pending'
        )
      end

      it 'leaves the answer to the job' do
        expect { ask }.to have_enqueued_job(LineupAssistant::AnswerJob).once
      end

      it 'returns to the tab' do
        ask

        expect(response).to redirect_to(team_path(team, anchor: 'assistant'))
      end

      it 'opens the question when asked from the log' do
        post team_assistant_questions_path(team), params: { assistant_question: { question: text }, back_to: 'log' }

        expect(response).to redirect_to(team_assistant_question_path(team, AssistantQuestion.last))
      end

      it 'returns to the log when refused there' do
        post team_assistant_questions_path(team), params: { assistant_question: { question: 'a' }, back_to: 'log' }

        expect(response).to redirect_to(team_assistant_questions_path(team))
      end

      it 'asks about the next tour while the current one is being played' do
        tour.locked!
        upcoming = create(:tour, league: team.league)
        ask

        expect(AssistantQuestion.last.tour).to eq(upcoming)
      end

      context 'when the question is too short' do
        let(:text) { ' ab ' }

        it_behaves_like 'a refused question', :length
      end

      context 'when the question is too long' do
        let(:text) { 'я' * 501 }

        it_behaves_like 'a refused question', :length

        # the flash lives in the session cookie, which holds 4 KB
        it 'survives a text too heavy for the cookie' do
          post team_assistant_questions_path(team), params: { assistant_question: { question: '🤖' * 501 } }

          expect(response).to redirect_to(team_path(team, anchor: 'assistant'))
        end
      end

      context 'when the daily limit is used up, on another team as well' do
        before do
          other_team = create(:team, user: admin)
          create_list(:assistant_question, 10, team: team, tour: tour, status: :answered)
          create_list(:assistant_question, 10, team: other_team, tour: tour, status: :failed)
        end

        it_behaves_like 'a refused question', :daily_limit
      end

      context 'when an older question left the daily window' do
        before do
          create_list(:assistant_question, 19, team: team, tour: tour, status: :answered)
          create(:assistant_question, team: team, tour: tour, status: :answered, created_at: 25.hours.ago)
        end

        it { expect { ask }.to change(AssistantQuestion, :count).by(1) }
      end

      context 'when another question is in progress' do
        before { create(:assistant_question, team: team, tour: tour) }

        it_behaves_like 'a refused question', :in_progress
      end

      context 'when the pending question has expired' do
        before { create(:assistant_question, team: team, tour: tour, created_at: 6.minutes.ago) }

        it { expect { ask }.to change(AssistantQuestion, :count).by(1) }
      end
    end
  end

  describe 'GET #fragment' do
    let(:question) { create(:assistant_question, team: team, tour: tour, **attributes) }
    let(:attributes) { {} }

    def page
      response.parsed_body
    end

    def copy(key)
      I18n.t("teams.assistant.#{key}", locale: :en)
    end

    context 'when logged out' do
      it 'asks to sign in' do
        get fragment_team_assistant_question_path(team, question)

        expect(response).to redirect_to('/users/sign_in')
      end
    end

    context 'when the team belongs to somebody else' do
      it 'returns to the team page' do
        sign_in create(:admin)
        get fragment_team_assistant_question_path(team, question)

        expect(response).to redirect_to(team_path(team))
      end
    end

    context 'when the question belongs to another team' do
      it 'is not found' do
        sign_in admin
        foreign = create(:assistant_question)
        get fragment_team_assistant_question_path(team, foreign)

        expect(response).to have_http_status(:not_found)
      end
    end

    context 'with an admin on his own team' do
      before do
        sign_in admin
        get fragment_team_assistant_question_path(team, question)
      end

      it 'renders the fragment alone' do
        expect(response.body).not_to include('<html')
      end

      it 'keeps polling a pending question' do
        expect(page.at_css('.assistant-question')['data-poll-url'])
          .to eq(fragment_team_assistant_question_path(team, question))
      end

      it 'says a pending question is being answered' do
        expect(page.text).to include(copy('pending'))
      end

      context 'when answered with a lineup' do
        let(:player) { create(:player, first_name: 'Darwin', name: 'Nunez') }
        let(:attributes) do
          {
            status: :answered, reply: 'Start Nunez', risks: ['Leao is tired'], formation: '4-3-3',
            lineup: [
              { slot: 10, position: 'W/A', player_id: player.id, malus: 0.0 },
              { slot: 11, position: 'Pc', player_id: player.id, malus: 1.5 }
            ]
          }
        end

        def rows
          page.css('.assistant-lineup-row')
        end

        it { expect(page.text).to include('Start Nunez', 'Leao is tired', '4-3-3') }

        it 'stops polling' do
          expect(page.at_css('[data-poll-url]')).to be_nil
        end

        it 'links a player to his page' do
          expect(rows.last.at_css("a[href='#{player_path(player)}']").text).to eq('Darwin Nunez')
        end

        it 'names the positions of a slot' do
          expect(rows.map { |row| row.css('.player-position').map(&:text) }).to eq([%w[W FW], %w[ST]])
        end

        it 'shows the malus only where there is one' do
          expect(rows.map { |row| row.at_css('.assistant-lineup-malus')&.text }).to eq([nil, '-1.5'])
        end
      end

      context 'when the lineup did not pass the check' do
        let(:attributes) { { status: :answered, reply: 'Start Nunez', formation: '', lineup_rejected: true } }

        it { expect(page.text).to include('Start Nunez', copy('lineup_rejected')) }
        it { expect(page.at_css('.assistant-lineup-row')).to be_nil }
      end

      context 'when failed' do
        let(:attributes) { { status: :failed, error: 'Anthropic::Errors::AuthenticationError: secret detail' } }

        it { expect(page.text).to include(copy('failed')) }
        it { expect(response.body).not_to include('secret detail') }
        it { expect(page.at_css('[data-poll-url]')).to be_nil }
      end

      context 'when pending for too long' do
        let(:attributes) { { created_at: 6.minutes.ago } }

        it { expect(page.text).to include(copy('failed')) }
        it { expect(page.at_css('[data-poll-url]')).to be_nil }
      end

      context 'with markup in the texts' do
        let(:attributes) do
          {
            status: :answered, question: '<script>ask()</script>', reply: '<script>answer()</script>',
            risks: ['<script>risk()</script>']
          }
        end

        it { expect(response.body).not_to include('<script>') }

        it 'shows it as text' do
          expect(page.text).to include('<script>ask()</script>', '<script>answer()</script>', '<script>risk()</script>')
        end
      end
    end
  end

  describe 'the log pages' do
    let!(:question) { create(:assistant_question, team: team, tour: tour, status: :answered, reply: 'Start Doe') }
    let(:paths) { [team_assistant_questions_path(team), team_assistant_question_path(team, question)] }

    def page
      response.parsed_body
    end

    def row
      page.at_css("a.assistant-log-row[href='#{paths.last}']")
    end

    it 'are closed to a guest' do
      paths.each { |path| get path }

      expect(response).to redirect_to('/users/sign_in')
    end

    it 'are closed to another admin', :aggregate_failures do
      sign_in create(:admin)

      paths.each do |path|
        get path
        expect(response).to redirect_to(team_path(team))
      end
    end

    context 'with an admin on his own team' do
      before do
        create(:assistant_call, assistant_question: question, cost: 0.1, input_tokens: 1000, duration_ms: 1500)
        create(:assistant_call, assistant_question: question, cost: 0.02, input_tokens: 500, duration_ms: 500,
                                prompt: "<context>\n{\"a\":1}\n</context>", response: '<b>raw</b>')
        create(:assistant_call, cost: 5)
        sign_in admin
      end

      it 'lists a question with the totals of its calls', :aggregate_failures do
        get paths.first

        expect(row.at_css('.assistant-log-cost').text.strip).to eq('$0.1200')
        expect(row.at_css('.assistant-log-tokens').text.strip).to eq('1500 / 20')
        expect(row.at_css('.assistant-log-duration').text.strip).to eq('2.0 s')
      end

      it 'sums up what was spent on this team and on all teams of the user', :aggregate_failures do
        other = create(:assistant_question, team: create(:team, user: admin))
        create(:assistant_call, assistant_question: other, cost: 1)
        get paths.first

        expect(page.css('.assistant-log-sum').map(&:text)).to eq(['$0.1200', '$1.1200'])
        expect(page.at_css('.assistant-log-total').text).to include('Calls: 2', 'Calls: 3')
      end

      it 'lists a question without calls' do
        question.assistant_calls.destroy_all
        get paths.first

        expect(row.at_css('.assistant-log-cost').text.strip).to eq('—')
      end

      it 'loads the absences of the whole squad at once' do
        create_list(:player_team, 2, team: team)
        queries = []
        callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('FROM "player_absences"') }
        ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { get paths.first }

        expect(queries.size).to eq(1)
      end

      it 'opens without any questions' do
        question.destroy!
        get paths.first

        expect(page.text).to include('No calls yet')
      end

      it 'shows every call of a question', :aggregate_failures do
        get paths.last

        expect(page.css('.assistant-call').size).to eq(2)
        expect(page.css('.assistant-call').last.text).to include('$0.0200', '0.5 s', '<b>raw</b>', "{\n  \"a\": 1\n}")
        expect(page.at_css('.assistant-reply').text).to eq('Start Doe')
      end

      it 'names the error of a failed question' do
        question.update!(status: :failed, error: 'Anthropic timed out')
        get paths.last

        expect(page.text).to include('Anthropic timed out')
      end

      it 'does not find a question of another team' do
        get team_assistant_question_path(team, create(:assistant_question))

        expect(response).to have_http_status(:not_found)
      end

      it 'is linked from the menu' do
        get team_path(team)

        expect(page.at_css(".league-links a[href='#{paths.first}']")).to be_present
      end
    end
  end
end
