RSpec.describe JoinPayment do
  subject(:payment) { create(:join_payment) }

  it { is_expected.to belong_to(:join_charge) }
  it { is_expected.to validate_uniqueness_of(:invoice_id) }

  it 'lists only what the bank has not finished with as unsettled' do
    open = %i[created processing hold].map { |status| create(:join_payment, status: status) }
    %i[success failure reversed expired].each { |status| create(:join_payment, status: status) }

    expect(described_class.unsettled).to match_array(open)
  end
end
