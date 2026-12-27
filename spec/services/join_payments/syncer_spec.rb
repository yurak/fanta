RSpec.describe JoinPayments::Syncer do
  let(:client) { instance_double(Monobank::Client) }

  before do
    allow(Monobank).to receive(:enabled?).and_return(true)
    allow(Monobank::Client).to receive(:new).and_return(client)
  end

  context 'when the bank answers about one of two invoices' do
    let(:broken) { create(:join_payment) }
    let(:good) { create(:join_payment) }

    before do
      allow(client).to receive(:invoice_status).with(broken.invoice_id).and_raise(Monobank::Error)
      allow(client).to receive(:invoice_status).with(good.invoice_id).and_return({ 'status' => 'success' })
    end

    it 'settles that one and counts the other', :aggregate_failures do
      expect(described_class.call).to eq(checked: 2, failed: 1)
      expect(good.join_charge.reload).to be_paid
    end
  end

  it 'notices a refund made in the bank cabinet' do
    charge = create(:join_charge, :paid, join: create(:join, :rejected))
    payment = create(:join_payment, join_charge: charge, status: :success)
    allow(client).to receive(:invoice_status).with(payment.invoice_id).and_return({ 'status' => 'reversed' })

    described_class.call

    expect(charge.reload).to be_refunded
  end

  it 'does not ask about payments that are over' do
    create(:join_payment, join_charge: create(:join_charge, :paid), status: :success)
    create(:join_payment, status: :failure)

    expect(described_class.call).to eq(checked: 0, failed: 0)
  end

  it 'finds out that an invoice has expired' do
    payment = create(:join_payment)
    allow(client).to receive(:invoice_status).and_return({ 'status' => 'expired' })
    described_class.call

    expect(payment.reload).to be_expired
  end

  it 'finds a refund nobody waited for on the daily run' do
    payment = create(:join_payment, join_charge: create(:join_charge, :paid), status: :success)
    allow(client).to receive(:invoice_status).and_return({ 'status' => 'reversed' })
    described_class.call(refunds: true)

    expect(payment.join_charge.reload).to be_refunded
  end

  it 'stays quiet without a token' do
    allow(Monobank).to receive(:enabled?).and_return(false)
    create(:join_payment)

    expect(described_class.call).to eq(checked: 0, failed: 0)
  end
end
