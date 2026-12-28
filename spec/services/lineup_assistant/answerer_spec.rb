RSpec.describe LineupAssistant::Answerer do
  subject(:answer) { described_class.call(question) }

  let(:question) { create(:assistant_question) }
  let(:squad) { formation_squad(question.team, team_module) }
  let(:valid) { payload_for(team_module, squad, risks: ['Doe is doubtful']) }
  let(:calls) { [] }
  let(:payloads) { [valid] }

  before do
    allow(LineupAssistant::Client).to receive(:call) do |question:, system:, prompt:|
      calls << { question: question, system: system, prompt: prompt }
      LineupAssistant::Client::Reply.new(payload: payloads.fetch(calls.size - 1), model: 'claude-opus-5-6',
                                         input_tokens: 100, output_tokens: 10)
    end
    allow(Tours::ScheduleRefresher).to receive(:call)
    allow(Rollbar).to receive(:error)
  end

  def team_module
    TeamModule.order(:id).first
  end

  def invalid
    valid.merge('formation' => '9-9-9')
  end

  def prompts
    calls.pluck(:prompt)
  end

  it 'saves the answer', :aggregate_failures do
    answer

    expect(question.reload).to have_attributes(status: 'answered', reply: 'Field them', formation: team_module.name,
                                               risks: ['Doe is doubtful'], lineup_rejected: false,
                                               model: 'claude-opus-5-6', input_tokens: 100, output_tokens: 10)
    expect(question.lineup.pluck('player_id')).to eq(squad.map { |_, player| player.id })
  end

  it 'sends the context and the question in separate blocks', :aggregate_failures do
    answer

    expect(prompts.first).to include('<question>', question.question, '</question>')
    expect(JSON.parse(prompts.first[%r{<context>\n(.*)\n</context>}m, 1])).to include('players', 'formations')
    expect(prompts.first).not_to include(question.user.email)
  end

  { 'ua' => 'Ukrainian', 'en' => 'English' }.each do |locale, language|
    it "asks for the language of the question, falling back to #{language} for the #{locale} locale" do
      question.user.update!(locale: locale)
      answer

      expect(calls.first[:system])
        .to include("in the language of the question. Only when that language is unclear, write them in #{language}.")
    end
  end

  it 'has the call logged under the question' do
    answer

    expect(calls.pluck(:question)).to eq([question])
  end

  it 'explains the malus numbers' do
    answer

    expect(calls.first[:system]).to include('allowed_positions', 'subtracted')
  end

  it 'keeps the eleven out of the text' do
    answer

    expect(calls.first[:system]).to include('do not list the eleven')
  end

  context 'without a lineup in the answer' do
    let(:payloads) { [valid.merge('lineup' => [], 'formation' => team_module.name)] }

    it 'saves no formation' do
      answer

      expect(question.reload).to have_attributes(status: 'answered', formation: '', lineup: [], lineup_rejected: false)
    end
  end

  context 'when the first lineup does not pass the check' do
    let(:payloads) { [invalid, valid] }

    it 'asks once more naming the problems', :aggregate_failures do
      answer

      expect(prompts.size).to eq(2)
      expect(prompts.last).to include(prompts.first, 'Formation "9-9-9" does not exist')
      expect(question.reload).to have_attributes(formation: team_module.name, lineup_rejected: false,
                                                 input_tokens: 200, output_tokens: 20)
    end
  end

  context 'when the second lineup does not pass the check either' do
    let(:payloads) { [invalid, invalid] }

    it 'keeps the text without a lineup' do
      answer

      expect(question.reload).to have_attributes(status: 'answered', reply: 'Field them', formation: '', lineup: [],
                                                 lineup_rejected: true)
    end
  end

  context 'when the correction call fails' do
    before do
      first = LineupAssistant::Client::Reply.new(payload: invalid, model: 'claude-opus-5-6', input_tokens: 100,
                                                 output_tokens: 10)
      attempts = 0
      allow(LineupAssistant::Client).to receive(:call) do
        attempts += 1
        attempts == 1 ? first : raise(LineupAssistant::Client::Error, 'timeout')
      end
    end

    it 'keeps the first reply without a lineup', :aggregate_failures do
      answer

      expect(question.reload).to have_attributes(status: 'answered', reply: 'Field them', risks: ['Doe is doubtful'],
                                                 formation: '', lineup: [], lineup_rejected: true, error: nil,
                                                 input_tokens: 100, output_tokens: 10)
      expect(Rollbar).to have_received(:error)
    end
  end

  context 'when the call fails' do
    before do
      allow(LineupAssistant::Client).to receive(:call).and_raise(LineupAssistant::Client::Error, 'x' * 300)
    end

    it 'marks the question failed', :aggregate_failures do
      answer

      expect(question.reload).to be_failed
      expect(question.error).to start_with('LineupAssistant::Client::Error: xxx')
      expect(question.error.length).to eq(255)
      expect(Rollbar).to have_received(:error)
    end
  end

  context 'when the question is not pending' do
    let(:question) { create(:assistant_question, status: :failed) }

    it 'leaves it alone' do
      answer

      expect(LineupAssistant::Client).not_to have_received(:call)
    end
  end

  describe 'availability refresh' do
    let(:tournament_attributes) { { live_scores_enabled: true, source: :fotmob } }

    before { tournament_round.tournament.update!(tournament_attributes) }

    def tournament_round
      question.tour.tournament_round
    end

    def checked(time)
      squad_player(question.team, Position::STRIKER).tap do |player|
        create(:tournament_match, tournament_round: tournament_round, host_club: player.club, page_url: '/matches/x',
                                  absences_checked_at: time)
      end
    end

    it 'refreshes a round never checked' do
      answer

      expect(Tours::ScheduleRefresher)
        .to have_received(:call).with(tournament_round, budget: satisfy { |budget| budget.dup.take(100) == 10 })
    end

    it 'refreshes a round checked over a day ago' do
      checked(25.hours.ago)
      answer

      expect(Tours::ScheduleRefresher).to have_received(:call)
    end

    it 'skips a round checked today' do
      checked(1.hour.ago)
      answer

      expect(Tours::ScheduleRefresher).not_to have_received(:call)
    end

    context 'without live scores' do
      let(:tournament_attributes) { { live_scores_enabled: false, source: :fotmob } }

      it 'does not refresh' do
        answer

        expect(Tours::ScheduleRefresher).not_to have_received(:call)
      end
    end

    it 'refreshes a round whose pages gave no data, whatever the schedule pass says' do
      tournament_round.update!(schedule_refreshed_at: 1.hour.ago)
      checked(nil)
      answer

      expect(Tours::ScheduleRefresher).to have_received(:call)
    end

    context 'with another source' do
      let(:tournament_attributes) { { live_scores_enabled: true, source: :sofascore } }

      it 'does not refresh' do
        answer

        expect(Tours::ScheduleRefresher).not_to have_received(:call)
      end
    end

    it 'fails a question that expired during the refresh', :aggregate_failures do
      allow(Tours::ScheduleRefresher).to receive(:call) { question.update!(created_at: 6.minutes.ago) }
      answer

      expect(question.reload).to be_failed
      expect(LineupAssistant::Client).not_to have_received(:call)
    end

    it 'answers even when the refresh fails', :aggregate_failures do
      allow(Tours::ScheduleRefresher).to receive(:call).and_raise('boom')
      answer

      expect(question.reload).to be_answered
      expect(Rollbar).to have_received(:error)
    end
  end
end
