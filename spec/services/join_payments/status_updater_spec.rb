RSpec.describe JoinPayments::StatusUpdater do
  let(:team) { create(:team, :with_user) }
  let(:charge) { create(:join_charge, join: create(:join, :pending, team: team, user: team.user)) }
  let(:payment) { create(:join_payment, join_charge: charge) }

  def bank_says(status, at: '2026-12-24T10:00:00Z', about: payment, **rest)
    described_class.call(about, { 'status' => status, 'modifiedDate' => at }.merge(rest.stringify_keys))
  end

  it 'pays the charge on success' do
    bank_says('success')

    expect(charge.reload).to be_paid.and have_attributes(paid_manually: false, paid_at: be_present)
  end

  it 'tells the manager once, however often the bank repeats itself' do
    3.times { bank_says('success') }

    expect(Notification.join_paid.where(team: team, notifiable: payment).count).to eq(1)
  end

  it 'does not move the payment date on a repeat' do
    bank_says('success')

    expect { bank_says('success', at: '2026-12-25T10:00:00Z') }.not_to(change { charge.reload.paid_at })
  end

  it 'does not pay the charge while the bank is still processing' do
    bank_says('processing')

    expect(charge.reload).to be_unpaid.and be_checking
  end

  it 'keeps the reason of a failure' do
    bank_says('failure', failureReason: 'Недостатньо коштів')

    expect(payment.reload).to have_attributes(status: 'failure', failure_reason: 'Недостатньо коштів')
  end

  it 'ignores news older than what is known' do
    bank_says('processing', at: '2026-12-24T10:00:05Z')
    bank_says('created', at: '2026-12-24T10:00:00Z')

    expect(payment.reload).to be_processing
  end

  it 'ignores processing that arrives after success, even within the same second' do
    bank_says('success')
    bank_says('processing')

    expect([payment.reload.status, charge.reload.status]).to eq(%w[success paid])
  end

  it 'ignores a status it does not know' do
    expect { bank_says('teleported') }.not_to(change { payment.reload.status })
  end

  it 'marks the charge refunded when the money goes back' do
    bank_says('success')
    bank_says('reversed', at: '2026-12-25T10:00:00Z')

    expect(charge.reload).to be_refunded
  end

  it 'understands a full refund that keeps the status success' do
    bank_says('success', finalAmount: 60_000)
    bank_says('success', at: '2026-12-25T10:00:00Z', finalAmount: 0)

    expect(charge.reload).to be_refunded
  end

  it 'lets the manager pay again when the refund lands on an application sent anew' do
    bank_says('success')
    charge.join.rejected!
    charge.join.pending!
    bank_says('reversed')

    expect(charge.reload).to be_refunded.and be_payable
  end

  it 'does not congratulate a rejected manager' do
    charge.join.rejected!
    bank_says('success')

    expect(Notification.join_paid).to be_empty
  end

  it 'does not pay again on a success replayed after the refund' do
    %w[success reversed success].each { |status| bank_says(status) }

    expect(charge.reload).to be_refunded
  end

  context 'when the charge is paid twice' do
    let(:second) { create(:join_payment, join_charge: charge) }

    before do
      bank_says('success')
      bank_says('success', about: second)
    end

    it 'reports a refund due' do
      expect(charge.reload).to be_overpaid.and be_refund_due
    end

    it 'stays paid when the extra payment goes back' do
      bank_says('reversed', about: second)

      expect(charge.reload).to be_paid.and have_attributes(refund_due?: false)
    end
  end
end
