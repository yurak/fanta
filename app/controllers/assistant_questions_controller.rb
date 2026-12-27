class AssistantQuestionsController < ApplicationController
  before_action :require_assistant

  def show
    render partial: 'question', locals: { question: team.assistant_questions.find(params.expect(:id)) }
  end

  def create
    current_user.with_lock { new_question.save unless rejection }
    LineupAssistant::AnswerJob.perform_later(new_question) if new_question.persisted?

    redirect_to team_path(team, anchor: 'assistant'), alert: (t("teams.assistant.errors.#{rejection}") if rejection)
  end

  private

  def require_assistant
    redirect_to team_path(team) unless team.assistant_available_for?(current_user)
  end

  def team
    @team ||= Team.find(params.expect(:team_id))
  end

  def new_question
    @new_question ||= AssistantQuestion.new(question_params.merge(team: team, user: current_user, tour: team.assistant_tour))
  end

  def question_params
    params.expect(assistant_question: [:question])
  end

  def rejection
    return @rejection if defined?(@rejection)

    @rejection = rejection_reason
  end

  def rejection_reason
    return :length if new_question.invalid?
    return :in_progress if team.assistant_questions.in_progress.exists?

    :daily_limit if current_user.assistant_questions.last_day.count >= AssistantQuestion::DAILY_LIMIT
  end
end
