module LineupAssistant
  class Answerer < ApplicationService
    ERROR_LENGTH = 255
    AVAILABILITY_TTL = 1.day
    REFRESH_BUDGET = 10

    def initialize(question)
      @question = question
      @replies = []
    end

    def call
      return unless question.pending?

      refresh_availability
      ensure_not_expired
      save_answer(*checked_reply)
    rescue StandardError => e
      fail_question(e)
    end

    private

    attr_reader :question, :replies

    delegate :team, :tour, to: :question

    def ensure_not_expired
      raise Client::Error, 'Question expired before it was asked' if question.reload.stale?
    end

    def refresh_availability
      return unless availability_outdated?

      Tours::ScheduleRefresher.call(tour.tournament_round, budget: Scores::ScrapeBudget.new(limit: REFRESH_BUDGET))
    rescue StandardError => e
      Rollbar.error(e, assistant_question_id: question.id)
    end

    def availability_outdated?
      tournament = tour.tournament_round.tournament
      return false unless tournament.live_scores_enabled && tournament.fotmob?

      checked_at = team.absences_checked_at(tour)
      checked_at.nil? || checked_at < AVAILABILITY_TTL.ago
    end

    def checked_reply
      prompt = Prompt.user(Context.call(team, tour), question.question)
      reply, verifier = ask(prompt)
      return [reply, verifier] if verifier.errors.empty?

      corrected_reply(prompt, reply, verifier)
    end

    def corrected_reply(prompt, first_reply, first_verifier)
      ask(Prompt.correction(prompt, first_verifier.errors))
    rescue Client::Error => e
      Rollbar.error(e, assistant_question_id: question.id)
      [first_reply, first_verifier]
    end

    def ask(prompt)
      reply = Client.call(question: question, system: Prompt.system(question.user.locale), prompt: prompt)
      replies << reply

      [reply, LineupVerifier.new(team, tour, reply.payload)]
    end

    def save_answer(reply, verifier)
      lineup = verifier.lineup

      question.update!(
        status: :answered,
        reply: reply.payload['reply'],
        risks: reply.payload['risks'],
        lineup: lineup,
        formation: lineup.any? ? reply.payload['formation'] : '',
        lineup_rejected: verifier.errors.any?,
        model: reply.model,
        input_tokens: replies.sum(&:input_tokens),
        output_tokens: replies.sum(&:output_tokens)
      )
    end

    def fail_question(error)
      Rollbar.error(error, assistant_question_id: question.id)
      question.reload.update!(status: :failed, error: "#{error.class}: #{error.message}".truncate(ERROR_LENGTH))
    end
  end
end
