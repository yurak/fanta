RSpec.describe JoinPayments::InvoiceCanceller do
  subject(:cancel) { described_class.call(payment.join_charge) }

  let(:payment) { create(:join_payment) }
  let(:client) { instance_double(Monobank::Client, remove_invoice: {}) }

  before { allow(Monobank::Client).to receive(:new).and_return(client) }

  it 'withdraws an open invoice', :aggregate_failures do
    expect(cancel).to be(true)
    expect(payment.reload).to be_expired
  end

  it 'has nothing to do without an open invoice', :aggregate_failures do
    payment.expired!

    expect(cancel).to be(true)
    expect(client).not_to have_received(:remove_invoice)
  end

  it 'withdraws a failed invoice as well' do
    payment.failure!
    cancel

    expect(client).to have_received(:remove_invoice).with(payment.invoice_id)
  end

  context 'when the bank refuses' do
    before { allow(client).to receive(:remove_invoice).and_raise(Monobank::Error) }

    it 'is fine with an invoice that is already dead' do
      allow(client).to receive(:invoice_status).and_return({ 'status' => 'expired' })

      expect(cancel).to be(true)
    end

    it 'says no while the money is on its way' do
      allow(client).to receive(:invoice_status).and_return({ 'status' => 'processing' })

      expect(cancel).to be(false)
    end

    it 'says no when the bank is unreachable', :aggregate_failures do
      allow(client).to receive(:invoice_status).and_raise(Monobank::Error)

      expect(cancel).to be(false)
      expect(payment.reload).to be_created
    end
  end
end
