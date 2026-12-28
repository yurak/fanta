class AssistantQuestionsController < ApplicationController
  RESTORED_LENGTH = 500
  RESTORED_BYTES = 1500

  LOG_SIZE = 50

  helper_method :team, :question

  before_action :require_assistant

  def index
    @questions = team.assistant_questions.with_call_totals.includes(:tour)
                     .order(created_at: :desc, id: :desc).limit(LOG_SIZE).to_a
    @team_calls = AssistantCall.of_team(team)
    @user_calls = AssistantCall.of_user(current_user)
    ActiveRecord::Associations::Preloader.new(records: team.players.to_a, associations: %i[positions player_absences]).call
  end

  def show
    @calls = question.assistant_calls.order(:id).to_a
  end

  # What the page polls while the question is being answered.
  def fragment
    render partial: 'question', locals: { question: question }
  end

  def create
    current_user.with_lock { new_question.save unless rejection }
    LineupAssistant::AnswerJob.perform_later(new_question) if new_question.persisted?

    flash.update(rejection_flash) if rejection
    redirect_to asked_path
  end

  private

  def require_assistant
    redirect_to team_path(team) unless team.assistant_available_for?(current_user)
  end

  def team
    @team ||= Team.find(params.expect(:team_id))
  end

  def question
    @question ||= team.assistant_questions.find(params.expect(:id))
  end

  def new_question
    @new_question ||= AssistantQuestion.new(question_params.merge(team: team, user: current_user, tour: team.assistant_tour))
  end

  def question_params
    params.expect(assistant_question: [:question])
  end

  # Asked from the log, a question opens on its own page, where the answer and its cost show up.
  def asked_path
    return team_path(team, anchor: 'assistant') unless params[:back_to] == 'log'

    rejection ? team_assistant_questions_path(team) : team_assistant_question_path(team, new_question)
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
