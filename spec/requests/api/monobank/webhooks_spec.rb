RSpec.describe 'Api::Monobank::Webhooks' do
  let(:payment) { create(:join_payment) }
  let(:body) { { invoiceId: payment.invoice_id, status: 'success', modifiedDate: '2026-12-24T10:00:00Z' }.to_json }
  let(:signed) { true }

  def deliver
    post api_monobank_webhooks_path, params: body, headers: { 'X-Sign' => 'sig', 'CONTENT_TYPE' => 'application/json' }
  end

  before { allow(Monobank::WebhookVerifier).to receive(:call).with(body, 'sig').and_return(signed) }

  it 'pays the charge without a login', :aggregate_failures do
    deliver

    expect(response).to have_http_status(:ok)
    expect(payment.join_charge.reload).to be_paid
  end

  context 'with a forged signature' do
    let(:signed) { false }

    it 'changes nothing', :aggregate_failures do
      deliver

      expect(response).to have_http_status(:forbidden)
      expect(payment.join_charge.reload).to be_unpaid
    end
  end

  context 'with an invoice we do not know' do
    let(:body) { { invoiceId: 'nope', status: 'success' }.to_json }

    it 'asks the bank to repeat' do
      deliver

      expect(response).to have_http_status(:not_found)
    end
  end

  context 'with a real signature' do
    let(:key) { OpenSSL::PKey::EC.generate('prime256v1') }

    before do
      allow(Monobank::WebhookVerifier).to receive(:call).and_call_original
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      allow(Monobank::Client).to receive(:new)
        .and_return(instance_double(Monobank::Client, public_key: Base64.strict_encode64(key.public_to_pem)))
    end

    def deliver_signed(text)
      post api_monobank_webhooks_path, params: text, headers: {
        'X-Sign' => Base64.strict_encode64(key.sign('SHA256', text)), 'CONTENT_TYPE' => 'text/plain'
      }
    end

    it 'checks the body exactly as it was sent' do
      deliver_signed(body)

      expect(payment.join_charge.reload).to be_paid
    end

    it 'answers 400 to a body that is not JSON' do
      deliver_signed('oops')

      expect(response).to have_http_status(:bad_request)
    end
  end
end
