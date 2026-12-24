RSpec.describe JoinCharge do
  subject(:charge) { create(:join_charge, :paid, join: join) }

  let(:join) { create(:join, :pending) }

  it { is_expected.to belong_to(:join) }
  it { is_expected.to have_many(:payments).dependent(:destroy) }

  shared_examples 'refund state' do |due|
    it "refund_due? is #{due}" do
      expect(charge.reload.refund_due?).to be(due)
    end

    it "the scope agrees (#{due})" do
      expect(described_class.refund_due.exists?(charge.id)).to be(due)
    end
  end

  context 'with one successful payment' do
    before { create(:join_payment, join_charge: charge, status: :success) }

    it_behaves_like 'refund state', false
  end

  context 'with two successful payments' do
    before { create_list(:join_payment, 2, join_charge: charge, status: :success) }

    it_behaves_like 'refund state', true
  end

  context 'when paid both by hand and through the bank' do
    before do
      charge.update!(paid_manually: true)
      create(:join_payment, join_charge: charge, status: :success)
    end

    it_behaves_like 'refund state', true
  end

  context 'when the join was rejected' do
    let(:join) { create(:join, :rejected) }

    context 'with the money received' do
      before { create(:join_payment, join_charge: charge, status: :success) }

      it_behaves_like 'refund state', true
    end

    context 'with the money already returned' do
      before { create(:join_payment, join_charge: charge, status: :reversed) }

      it_behaves_like 'refund state', false
    end
  end
end
