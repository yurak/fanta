RSpec.describe 'JoinPayments' do
  let(:user) { create(:user) }
  let(:join) { create(:join, :pending, user: user) }
  let(:client) { instance_double(Monobank::Client) }

  before do
    allow(Monobank::Client).to receive(:new).and_return(client)
    sign_in user
  end

  describe 'POST #create' do
    subject(:pay) { post join_payment_path(join) }

    let!(:charge) { create(:join_charge, join: join, amount: 30_000) }

    context 'when the bank answers' do
      before do
        allow(client).to receive(:create_invoice).and_return({ 'invoiceId' => 'i', 'pageUrl' => 'https://pay.mbnk.biz/i' })
        pay
      end

      it { expect(response).to redirect_to('https://pay.mbnk.biz/i') }

      it 'tells the bank where to come back' do
        expect(client).to have_received(:create_invoice).with(
          hash_including(redirect_url: join_url(join, returned: 1), webhook_url: 'http://www.example.com/api/monobank/webhooks')
        )
      end
    end

    it 'explains itself when the bank is down', :aggregate_failures do
      allow(client).to receive(:create_invoice).and_raise(Monobank::Error)
      pay

      expect(response).to redirect_to(join_path(join))
      expect(flash[:alert]).to eq(I18n.t('join.payment.bank_unavailable', locale: user.locale))
    end

    it 'does not go to the bank for a paid application' do
      charge.paid!
      pay

      expect(response).to redirect_to(join_path(join))
    end

    it 'refuses an application of somebody else' do
      other = create(:join_charge)
      post join_payment_path(other.join)

      expect(response).to redirect_to(joins_path)
    end

    it 'refuses an application without a charge' do
      post join_payment_path(create(:join, :pending, user: user, tournament: create(:tournament)))

      expect(response).to redirect_to(joins_path)
    end
  end

  describe 'the page of an application' do
    it 'keeps the Telegram button when there is nothing to pay online', :aggregate_failures do
      get join_path(join)

      expect(response.body).to include('join-submitted-tg-icon')
      expect(response.body).not_to include(join_payment_path(join))
    end

    it 'shows the amount, the discount and the button' do
      create(:join_charge, join: join, amount: 30_000, discount_kind: :newcomer, discount_percent: 50)
      get join_path(join)

      expect(response.body).to include('300 ₴').and include('600 ₴').and include('50%').and include(join_payment_path(join))
    end

    it 'says that the bank declined the payment and offers another try' do
      create(:join_payment, join_charge: create(:join_charge, join: join), status: :failure)
      get join_path(join)

      expect(response.body).to include(I18n.t('join.payment.failed', locale: user.locale)).and include(join_payment_path(join))
    end

    it 'has no button for a rejected application' do
      create(:join_charge, join: join)
      join.rejected!
      get join_path(join)

      expect(response.body).not_to include(join_payment_path(join))
    end

    it 'keeps an approved application in the list until it is paid' do
      create(:join_charge, join: join, amount: 30_000)
      join.approved!
      get joins_path

      expect(response.body).to include('300 ₴')
    end

    it 'has no button while the bank is processing' do
      create(:join_payment, join_charge: create(:join_charge, join: join), status: :processing)
      get join_path(join)

      expect(response.body).not_to include(join_payment_path(join))
    end

    it 'learns about the payment on return, ahead of the webhook', :aggregate_failures do
      create(:join_payment, join_charge: create(:join_charge, join: join))
      allow(client).to receive(:invoice_status).and_return({ 'status' => 'success' })
      get join_path(join, returned: 1)

      expect(response.body).to include(I18n.t('join.payment.state.paid', locale: user.locale))
      expect(response.body).not_to include(join_payment_path(join))
    end

    it 'opens on return even if the bank is down' do
      create(:join_payment, join_charge: create(:join_charge, join: join))
      allow(client).to receive(:invoice_status).and_raise(Monobank::Error)
      get join_path(join, returned: 1)

      expect(response).to be_successful
    end

    it 'shows the payment in the list of applications' do
      create(:join_charge, join: join, amount: 30_000)
      get joins_path

      expect(response.body).to include('300 ₴').and include(join_path(join))
    end
  end
end
