RSpec.describe Joins::Submitter do
  let(:tournament) { create(:tournament, subscription_price: 600) }
  let(:join) { create(:join, tournament: tournament) }

  before { allow(Monobank).to receive(:enabled?).and_return(true) }

  it 'submits a new application and charges for it' do
    described_class.call(join)

    expect(join.reload).to be_pending.and have_attributes(charge: have_attributes(amount: 30_000, status: 'unpaid'))
  end

  it 'keeps the amount when the tournament price changes later' do
    described_class.call(join)
    tournament.update!(subscription_price: 900)
    described_class.call(join.reload)

    expect(join.reload.charge.amount).to eq(30_000)
  end

  it 'does not charge an application submitted before the launch' do
    old = create(:join, :pending, tournament: tournament)
    described_class.call(old)

    expect(old.reload.charge).to be_nil
  end

  it 'leaves an approved application approved' do
    approved = create(:join, :approved, tournament: tournament)
    described_class.call(approved)

    expect(approved.reload).to be_approved.and have_attributes(charge: nil)
  end

  context 'when a rejected application is sent again' do
    let(:join) { create(:join, :rejected, tournament: tournament) }

    it 'keeps a payment that was not returned' do
      charge = create(:join_charge, :paid, join: join)
      described_class.call(join.reload)

      expect(charge.reload).to be_paid
    end

    it 'asks for money again when it was returned' do
      charge = create(:join_charge, join: join, status: :refunded, paid_at: 1.day.ago)
      described_class.call(join.reload)

      expect(charge.reload).to have_attributes(status: 'unpaid', amount: 30_000, paid_at: nil)
    end
  end

  shared_examples 'a submission without a charge' do
    it 'only submits' do
      described_class.call(join)

      expect(join.reload).to be_pending.and have_attributes(charge: nil)
    end
  end

  context 'without a bank token' do
    before { allow(Monobank).to receive(:enabled?).and_return(false) }

    it_behaves_like 'a submission without a charge'
  end

  context 'without a price' do
    let(:tournament) { create(:tournament, subscription_price: nil) }

    it_behaves_like 'a submission without a charge'
  end

  context 'with a fanta tournament' do
    let(:tournament) { create(:fanta_tournament, subscription_price: 600) }

    it_behaves_like 'a submission without a charge'
  end
end
