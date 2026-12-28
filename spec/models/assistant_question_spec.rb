RSpec.describe AssistantQuestion do
  subject(:assistant_question) { create(:assistant_question) }

  describe 'Associations' do
    it { is_expected.to belong_to(:team) }
    it { is_expected.to belong_to(:user) }
    it { is_expected.to belong_to(:tour) }

    %i[team user tour].each do |owner|
      it "goes away with the #{owner}" do
        assistant_question.public_send(owner).destroy

        expect(described_class.exists?(assistant_question.id)).to be(false)
      end
    end
  end

  describe 'Enums' do
    it { is_expected.to define_enum_for(:status).with_values(pending: 0, answered: 1, failed: 2) }
  end

  describe 'Validations' do
    it { is_expected.to validate_length_of(:question).is_at_least(3).is_at_most(500) }

    it 'strips the question before validating it' do
      expect(build(:assistant_question, question: "  ab \n ")).not_to be_valid
    end

    it 'stores the question stripped' do
      expect(create(:assistant_question, question: "  Who plays? \n").question).to eq('Who plays?')
    end
  end

  describe 'Scopes' do
    it 'returns the newest five first' do
      questions = Array.new(6) { |i| create(:assistant_question, created_at: (10 - i).minutes.ago) }

      expect(described_class.recent).to eq(questions.last(5).reverse)
    end

    it 'counts a pending question in progress until it times out' do
      fresh = create(:assistant_question, created_at: 4.minutes.ago)
      create(:assistant_question, created_at: 6.minutes.ago)
      create(:assistant_question, status: :answered)

      expect(described_class.in_progress).to eq([fresh])
    end

    it 'covers a rolling day' do
      recent = create(:assistant_question, created_at: 23.hours.ago)
      create(:assistant_question, created_at: 25.hours.ago)

      expect(described_class.last_day).to eq([recent])
    end
  end

  describe '#stale?' do
    it 'is true for a question pending for too long' do
      expect(build(:assistant_question, created_at: 6.minutes.ago)).to be_stale
    end

    it 'is false for a fresh pending question' do
      expect(build(:assistant_question, created_at: 4.minutes.ago)).not_to be_stale
    end

    it 'is false for an old answered question' do
      expect(build(:assistant_question, status: :answered, created_at: 1.hour.ago)).not_to be_stale
    end
  end
end
