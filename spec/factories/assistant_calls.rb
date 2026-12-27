FactoryBot.define do
  factory :assistant_call do
    assistant_question
    model { 'claude-opus-5-6' }
    stop_reason { 'end_turn' }
    system { 'Advise' }
    prompt { 'Who plays?' }
    input_tokens { 100 }
    output_tokens { 10 }
  end
end
