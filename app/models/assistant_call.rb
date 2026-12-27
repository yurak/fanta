# One request to the Claude API. A question takes one, or two when the first lineup fails the check.
class AssistantCall < ApplicationRecord
  ERROR_LENGTH = 255

  belongs_to :assistant_question

  normalizes :error, with: ->(error) { error.truncate(ERROR_LENGTH) }

  scope :of_team, ->(team) { where(assistant_question_id: team.assistant_questions.select(:id)) }
  scope :of_user, ->(user) { where(assistant_question_id: user.assistant_questions.select(:id)) }
end
