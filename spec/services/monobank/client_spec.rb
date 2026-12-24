RSpec.describe Monobank::Client do
  include WebMock::API

  subject(:client) { described_class.new }

  let(:order) { { amount: 30_000, reference: 'join-1-1', destination: 'Fee', redirect_url: 'https://a', webhook_url: 'https://b' } }
  let(:invoice_body) do
    { amount: 30_000, ccy: 980, merchantPaymInfo: { reference: 'join-1-1', destination: 'Fee' },
      redirectUrl: 'https://a', webHookUrl: 'https://b', validity: 86_400, paymentType: 'debit' }
  end
  let(:base) { 'https://api.monobank.ua/api/merchant' }

  before { allow(Monobank).to receive(:token).and_return('secret') }
  after { WebMock.reset! }

  it 'creates an invoice' do
    stub_request(:post, "#{base}/invoice/create")
      .with(headers: { 'X-Token' => 'secret' }, body: invoice_body)
      .to_return(body: { invoiceId: 'x', pageUrl: 'https://pay' }.to_json)

    expect(client.create_invoice(**order)).to eq('invoiceId' => 'x', 'pageUrl' => 'https://pay')
  end

  it 'reads a status' do
    stub_request(:get, "#{base}/invoice/status?invoiceId=x").to_return(body: { status: 'success' }.to_json)

    expect(client.invoice_status('x')).to eq('status' => 'success')
  end

  it 'accepts an empty answer to a removal' do
    stub_request(:post, "#{base}/invoice/remove").with(body: { invoiceId: 'x' }).to_return(body: '')

    expect(client.remove_invoice('x')).to eq({})
  end

  it 'turns an HTTP error into Monobank::Error' do
    stub_request(:get, %r{invoice/status}).to_return(status: 403, body: '{"errText":"forbidden"}')

    expect { client.invoice_status('x') }.to raise_error(Monobank::Error, /forbidden/)
  end

  it 'does not accept an invoice without a page' do
    stub_request(:post, %r{invoice/create}).to_return(body: '{}')

    expect { client.create_invoice(**order) }.to raise_error(Monobank::Error, /unexpected answer/)
  end

  it 'turns a timeout into Monobank::Error' do
    stub_request(:get, %r{invoice/status}).to_timeout

    expect { client.invoice_status('x') }.to raise_error(Monobank::Error)
  end

  it 'does not call the bank without a token' do
    allow(Monobank).to receive(:token).and_return(nil)

    expect { client.invoice_status('x') }.to raise_error(Monobank::Error, /not configured/)
  end
end
