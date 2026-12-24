RSpec.describe 'Manage::JoinCharges' do
  let(:tournament) { create(:tournament, subscription_price: 600) }
  let(:join) { create(:join, :pending, user: create(:user, name: 'Zpayer'), tournament: tournament) }
  let(:charge) { create(:join_charge, join: join) }
  let(:client) { instance_double(Monobank::Client, remove_invoice: {}) }

  before do
    allow(Monobank).to receive(:enabled?).and_return(true)
    allow(Monobank::Client).to receive(:new).and_return(client)
  end

  context 'when a regular user is logged in' do
    login_user

    it 'refuses', :aggregate_failures do
      patch manage_join_charge_path(charge.join), params: { amount: '0' }

      expect(response).to redirect_to(leagues_path)
      expect(charge.reload).to be_unpaid
    end
  end

  context 'when an admin is logged in' do
    login_admin

    it 'changes the amount and withdraws the open invoice', :aggregate_failures do
      payment = create(:join_payment, join_charge: charge)
      patch manage_join_charge_path(join), params: { amount: '450,50', tab: 'pending' }

      expect(charge.reload).to have_attributes(amount: 45_050, discount_kind: 'manual', status: 'unpaid')
      expect(payment.reload).to be_expired
    end

    it 'makes it free' do
      patch manage_join_charge_path(charge.join), params: { amount: '0' }

      expect(charge.reload).to be_paid.and be_free.and have_attributes(paid_manually: false)
    end

    it 'marks it paid' do
      patch manage_join_charge_path(charge.join), params: { amount: '600', mark_paid: '1' }

      expect(charge.reload).to be_paid.and have_attributes(paid_manually: true, amount: 60_000)
    end

    it 'marks paid an application from before the launch' do
      patch manage_join_charge_path(join), params: { amount: '500', mark_paid: '1' }

      expect(join.reload.charge).to be_paid.and have_attributes(amount: 50_000, base_amount: 60_000)
    end

    context 'when the bank is processing a payment' do
      before do
        create(:join_payment, join_charge: charge, status: :processing)
        allow(client).to receive(:remove_invoice).and_raise(Monobank::Error)
        allow(client).to receive(:invoice_status).and_return({ 'status' => 'processing' })
        patch manage_join_charge_path(join), params: { amount: '0' }
      end

      it { expect(charge.reload).to be_unpaid.and have_attributes(amount: 60_000) }
      it { expect(flash[:alert]).to be_present }
    end

    it 'does not touch a paid one' do
      charge.paid!
      patch manage_join_charge_path(join), params: { amount: '0' }

      expect(charge.reload.amount).to eq(60_000)
    end

    ['', 'abc', '-5', 'NaN', '1000000'].each do |amount|
      it "refuses #{amount.inspect} as an amount" do
        patch manage_join_charge_path(charge.join), params: { amount: amount }

        expect(charge.reload).to be_unpaid.and have_attributes(amount: 60_000)
      end
    end

    it 'records the return of money taken by hand' do
      charge.update!(status: :paid, paid_manually: true)
      join.rejected!
      post refund_manage_join_charge_path(join)

      expect(charge.reload).to be_refunded.and have_attributes(refund_due?: false)
    end

    it 'keeps it paid when only the extra money taken by hand is returned' do
      create(:join_payment, join_charge: charge, status: :success)
      charge.update!(status: :paid, paid_manually: true)
      post refund_manage_join_charge_path(join)

      expect(charge.reload).to be_paid.and have_attributes(refund_due?: false)
    end

    it 'can mark paid again after a refund' do
      charge.refunded!
      patch manage_join_charge_path(join), params: { amount: '600', mark_paid: '1' }

      expect(charge.reload).to be_paid
    end

    it 'rejects even when the bank does not answer' do
      create(:join_payment, join_charge: charge)
      allow(client).to receive(:remove_invoice).and_raise(Monobank::Error)
      allow(client).to receive(:invoice_status).and_raise(Monobank::Error)
      post reject_manage_join_path(join)

      expect(join.reload).to be_rejected
    end

    it 'withdraws the invoice of a rejected application' do
      payment = create(:join_payment, join_charge: charge)
      post reject_manage_join_path(join)

      expect(payment.reload).to be_expired
    end

    describe 'the list' do
      context 'with a paid and an unpaid application' do
        before do
          charge.paid!
          create(:join, :pending, user: create(:user, name: 'Zdebtor'), tournament: tournament)
        end

        it 'shows the paid one with its amount', :aggregate_failures do
          get manage_joins_path(payment: 'paid')

          expect(response.body).to include('Zpayer').and include('600 ₴')
          expect(response.body).not_to include('Zdebtor')
        end

        it 'asks before approving the unpaid one', :aggregate_failures do
          get manage_joins_path(payment: 'unpaid')

          expect(response.body).to include('Zdebtor').and include(I18n.t('manage.joins.charge.approve_unpaid_confirm'))
          expect(response.body).not_to include('Zpayer')
        end
      end

      context 'with a refund to make' do
        before do
          create(:join_payment, join_charge: charge, status: :success)
          charge.paid!
          join.rejected!
        end

        %w[pending rejected].each do |tab|
          it "warns about it on the #{tab} tab" do
            get manage_joins_path(tab: tab)

            expect(response.body).to include(I18n.t('manage.joins.charge.refund_rejected'))
          end
        end
      end
    end
  end
end
