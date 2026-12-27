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

  describe '.in_state' do
    include JoinPaymentsHelper

    def charge_with(*statuses, join_status: :pending, **attributes)
      create(:join_charge, join: create(:join, join_status), **attributes).tap do |record|
        statuses.each { |status| create(:join_payment, join_charge: record, amount: 60_000, status: status) }
      end
    end

    let!(:charges) do
      [
        charge_with,
        charge_with(:failure, :expired),
        charge_with(join_status: :rejected),
        charge_with(amount: 0, status: :paid),
        charge_with(:success, amount: 0, status: :paid, join_status: :rejected),
        charge_with(:processing),
        charge_with(:hold),
        charge_with(:hold, status: :refunded),
        charge_with(:success, status: :paid),
        charge_with(:success, :processing, status: :paid),
        charge_with(:success, :success, status: :paid),
        charge_with(:success, status: :paid, join_status: :rejected),
        charge_with(status: :paid, paid_manually: true),
        charge_with(:reversed, status: :refunded)
      ]
    end

    it 'covers every state' do
      expect(charges.map { |record| charge_state(record.reload).to_s }.uniq).to match_array(described_class::STATES)
    end

    described_class::STATES.each do |state|
      it "agrees with the badge for #{state}" do
        expected = charges.select { |record| charge_state(record.reload).to_s == state }

        expect(described_class.in_state(state)).to match_array(expected)
      end
    end
  end

  describe '.owed' do
    it 'leaves out what is paid, free or rejected' do
      owed = create(:join_charge)
      create(:join_charge, :paid)
      create(:join_charge, amount: 0)
      create(:join_charge, join: create(:join, :rejected))

      expect(described_class.owed).to contain_exactly(owed)
    end
  end

  describe '#received_amount' do
    it 'adds up money from the bank and by hand' do
      charge.update!(paid_manually: true)
      create(:join_payment, join_charge: charge, status: :success, amount: 30_000)
      create(:join_payment, join_charge: charge, status: :reversed, amount: 30_000)

      expect(charge.reload.received_amount).to eq(90_000)
    end
  end
end
