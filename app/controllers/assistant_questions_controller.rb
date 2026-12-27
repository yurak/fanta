class AssistantQuestionsController < ApplicationController
  RESTORED_LENGTH = 500
  RESTORED_BYTES = 1500

  before_action :require_assistant

  def show
    render partial: 'question', locals: { question: team.assistant_questions.find(params.expect(:id)) }
  end

  def create
    current_user.with_lock { new_question.save unless rejection }
    LineupAssistant::AnswerJob.perform_later(new_question) if new_question.persisted?

    flash.update(rejection_flash) if rejection
    redirect_to team_path(team, anchor: 'assistant')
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

  def rejection_flash
    text = new_question.question.to_s.truncate(RESTORED_LENGTH, omission: '').truncate_bytes(RESTORED_BYTES, omission: '')

    { alert: t("teams.assistant.errors.#{rejection}"), assistant_question: text }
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
