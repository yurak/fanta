RSpec.describe LineupAssistant::AnswerJob do
  it 'answers the question' do
    question = create(:assistant_question)
    allow(LineupAssistant::Answerer).to receive(:call)

    described_class.perform_now(question)

    expect(LineupAssistant::Answerer).to have_received(:call).with(question)
  end
end
