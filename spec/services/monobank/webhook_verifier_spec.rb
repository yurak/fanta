RSpec.describe Monobank::WebhookVerifier do
  let(:key) { OpenSSL::PKey::EC.generate('prime256v1') }
  let(:body) { '{"invoiceId":"x","status":"success"}' }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:client) { instance_double(Monobank::Client, public_key: encoded(key)) }

  before do
    allow(Rails).to receive(:cache).and_return(cache)
    allow(Monobank::Client).to receive(:new).and_return(client)
  end

  def encoded(key)
    Base64.strict_encode64(key.public_to_pem)
  end

  def sign(text, with: key)
    Base64.strict_encode64(with.sign('SHA256', text))
  end

  it 'accepts the signature of the bank' do
    expect(described_class.call(body, sign(body))).to be(true)
  end

  it 'rejects a body that was changed' do
    expect(described_class.call(body.sub('x', 'y'), sign(body))).to be(false)
  end

  it 'rejects garbage and an absent signature' do
    expect([described_class.call(body, 'zzz'), described_class.call(body, nil)]).to eq([false, false])
  end

  it 'picks up a rotated key' do
    cache.write(described_class::KEY_CACHE, encoded(OpenSSL::PKey::EC.generate('prime256v1')))

    expect(described_class.call(body, sign(body))).to be(true)
  end

  it 'does not ask the bank for the key on every forged call' do
    3.times { described_class.call(body, sign('other')) }

    expect(client).to have_received(:public_key).once
  end

  it 'fails closed when the key cannot be fetched' do
    allow(client).to receive(:public_key).and_raise(Monobank::Error)

    expect(described_class.call(body, sign(body))).to be(false)
  end
end
