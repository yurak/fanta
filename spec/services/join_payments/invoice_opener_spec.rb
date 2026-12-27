RSpec.describe JoinPayments::InvoiceOpener do
  subject(:open_invoice) { described_class.call(charge, redirect_url: 'https://site/joins/1', webhook_url: 'https://site/hook') }

  let(:charge) { create(:join_charge, amount: 30_000) }
  let(:client) { instance_double(Monobank::Client, remove_invoice: {}) }

  before do
    allow(Monobank::Client).to receive(:new).and_return(client)
    allow(client).to receive(:create_invoice).and_return({ 'invoiceId' => 'new', 'pageUrl' => 'https://pay/new' })
  end

  it 'opens an invoice for the amount of the charge', :aggregate_failures do
    expect(open_invoice).to eq('https://pay/new')
    expect(client).to have_received(:create_invoice).with(
      hash_including(amount: 30_000, reference: "join-#{charge.join_id}-1", redirect_url: 'https://site/joins/1',
                     webhook_url: 'https://site/hook')
    )
  end

  it 'gives the same page to a second click', :aggregate_failures do
    2.times { described_class.call(charge, redirect_url: 'https://a', webhook_url: 'https://b') }

    expect(client).to have_received(:create_invoice).once
    expect(charge.payments.count).to eq(1)
  end

  it 'opens a new one after a failure' do
    create(:join_payment, join_charge: charge, status: :failure)

    expect(open_invoice).to eq('https://pay/new')
  end

  it 'replaces one that has run out', :aggregate_failures do
    old = create(:join_payment, join_charge: charge, expires_at: 1.minute.ago)

    expect(open_invoice).to eq('https://pay/new')
    expect(old.reload).to be_expired
  end

  it 'does not open a second one when the old turns out to be paid', :aggregate_failures do
    old = create(:join_payment, join_charge: charge, expires_at: 1.minute.ago)
    allow(client).to receive(:remove_invoice).and_raise(Monobank::Error)
    allow(client).to receive(:invoice_status).with(old.invoice_id).and_return({ 'status' => 'success' })

    expect(open_invoice).to be_nil
    expect(charge.reload).to be_paid
  end

  it 'takes money again after a refund when the application is still alive' do
    charge.refunded!

    expect(open_invoice).to eq('https://pay/new')
  end

  it 'remembers that the old invoice is withdrawn even if the new one fails', :aggregate_failures do
    old = create(:join_payment, join_charge: charge, expires_at: 1.minute.ago)
    allow(client).to receive(:create_invoice).and_raise(Monobank::Error)

    expect { open_invoice }.to raise_error(Monobank::Error)
    expect(old.reload).to be_expired
  end

  it 'reports the bank being down rather than doing nothing' do
    create(:join_payment, join_charge: charge, expires_at: 1.minute.ago)
    allow(client).to receive(:remove_invoice).and_raise(Monobank::Error)
    allow(client).to receive(:invoice_status).and_raise(Monobank::Error)

    expect { open_invoice }.to raise_error(Monobank::Error)
  end

  shared_examples 'a refusal' do
    it 'opens nothing', :aggregate_failures do
      expect(open_invoice).to be_nil
      expect(client).not_to have_received(:create_invoice)
    end
  end

  context 'with a paid charge' do
    before { charge.paid! }

    it_behaves_like 'a refusal'
  end

  context 'with a free charge' do
    before { charge.update!(amount: 0) }

    it_behaves_like 'a refusal'
  end

  context 'with a rejected application' do
    before { charge.join.rejected! }

    it_behaves_like 'a refusal'
  end

  context 'when the bank is processing the previous payment' do
    before do
      create(:join_payment, join_charge: charge, status: :processing)
      allow(client).to receive(:remove_invoice).and_raise(Monobank::Error)
      allow(client).to receive(:invoice_status).and_return({ 'status' => 'processing' })
    end

    it_behaves_like 'a refusal'
  end
end
