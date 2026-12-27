RSpec.describe JoinCharges::History do
  subject(:history) { described_class.call(user) }

  let(:user) { create(:user) }

  def charge_for(join_status, *traits, **attributes)
    join = create(:join, join_status, user: user, tournament: create(:tournament))
    create(:join_charge, *traits, join: join, **attributes)
  end

  it 'returns paid and refunded charges, whatever happened to the application' do
    paid = charge_for(:approved, :paid, paid_at: 1.day.ago)
    rejected = charge_for(:rejected, :paid, paid_at: 2.days.ago)
    refunded = charge_for(:rejected, status: :refunded, paid_at: 3.days.ago)

    expect(history).to eq([paid, rejected, refunded])
  end

  it 'leaves out free and unpaid charges' do
    charge_for(:pending, :paid, amount: 0)
    declined = charge_for(:pending)
    create(:join_payment, join_charge: declined, status: :failure)

    expect(history).to be_empty
  end

  it 'includes any charge whose money is here, once', :aggregate_failures do
    by_bank = charge_for(:pending)
    create_list(:join_payment, 2, join_charge: by_bank, status: :success)
    by_hand = charge_for(:rejected, status: :refunded, paid_manually: true, paid_at: 1.day.ago)

    expect(history).to eq([by_hand, by_bank])
  end

  it 'puts the newer charge first when the time is the same' do
    time = 1.day.ago
    older = charge_for(:approved, :paid, paid_at: time)
    newer = charge_for(:approved, :paid, paid_at: time)

    expect(history).to eq([newer, older])
  end

  it 'leaves out charges of other managers' do
    create(:join_charge, :paid)

    expect(history).to be_empty
  end
end
