module LineupAssistant
  class AnswerJob < ApplicationJob
    def perform(question)
      Answerer.call(question)
    end
  end
end
