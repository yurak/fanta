RSpec.describe JoinPaymentsHelper do
  describe '#history_amount' do
    it 'adds up everything received' do
      charge = create(:join_charge, :paid)
      create_list(:join_payment, 2, join_charge: charge, status: :success)

      expect(helper.history_amount(charge.reload)).to eq('1200 ₴')
    end

    it 'falls back to the charge once the money was returned' do
      charge = create(:join_charge, status: :refunded, amount: 48_000)
      create(:join_payment, join_charge: charge, status: :reversed)

      expect(helper.history_amount(charge.reload)).to eq('480 ₴')
    end
  end

  describe '#manager_charge_state' do
    it 'has its own wording for a refund that is due' do
      charge = create(:join_charge, :paid_manually, join: create(:join, :rejected))

      expect(helper.manager_charge_state(charge)).to eq(I18n.t('join.payment.history.refund_due'))
    end

    it 'shares the other states with the applications' do
      expect(helper.manager_charge_state(create(:join_charge, status: :refunded))).to eq(I18n.t('join.payment.state.refunded'))
    end
  end

  describe '#payment_badge' do
    it 'carries the state in its class' do
      expect(helper.payment_badge(create(:join_charge, :paid)))
        .to eq(%(<span class="join-payment-badge join-payment-paid">#{I18n.t('join.payment.state.paid')}</span>))
    end
  end

  describe '#last_payment_declined?' do
    let(:charge) { create(:join_charge) }

    before { create(:join_payment, join_charge: charge, status: :failure) }

    it { expect(helper).to be_last_payment_declined(charge) }

    it 'no longer matters once the charge is paid' do
      charge.paid!

      expect(helper).not_to be_last_payment_declined(charge)
    end
  end
end
