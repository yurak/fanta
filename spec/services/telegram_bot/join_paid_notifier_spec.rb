RSpec.describe TelegramBot::JoinPaidNotifier do
  let(:user) { create(:user, locale: :ua) }
  let(:team) { create(:team, user: user, human_name: 'Rock&Roll') }
  let(:tournament) { create(:tournament, name: 'Zcup') }
  let(:charge) { create(:join_charge, join: create(:join, :pending, user: user, team: team, tournament: tournament)) }
  let(:payment) { create(:join_payment, join_charge: charge, amount: 30_000) }

  it 'tells the manager what was paid and for what' do
    allow(TelegramBot::Sender).to receive(:call)
    Notifications::DeliveryService.call(create(:notification, team: team, notifiable: payment, kind: :join_paid))

    expect(TelegramBot::Sender).to have_received(:call)
      .with(user, a_string_including('300 ₴', 'Zcup', 'Rock&amp;Roll', "/joins/#{charge.join_id}"), any_args)
  end
end
