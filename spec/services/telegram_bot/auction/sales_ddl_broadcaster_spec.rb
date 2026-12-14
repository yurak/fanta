# frozen_string_literal: true

require 'rails_helper'

RSpec.describe TelegramBot::Auction::SalesDdlBroadcaster do
  subject(:broadcaster) { described_class.new }

  let(:league) { create(:active_league) }

  before { allow(Notifications::Creator).to receive(:call) }

  context 'when league has no sales auction' do
    it 'does not call Notifications::Creator' do
      broadcaster.call
      expect(Notifications::Creator).not_to have_received(:call)
    end
  end

  context 'when sales auction has no deadline' do
    before { create(:auction, league: league, status: :sales, deadline: nil) }

    it 'does not call Notifications::Creator' do
      broadcaster.call
      expect(Notifications::Creator).not_to have_received(:call)
    end
  end

  context 'when the deadline is further away than the lead time' do
    before { create(:auction, league: league, status: :sales, deadline: 8.hours.from_now) }

    it 'does not call Notifications::Creator' do
      broadcaster.call
      expect(Notifications::Creator).not_to have_received(:call)
    end
  end

  context 'when the deadline is within the lead time' do
    let(:auction) { create(:auction, league: league, status: :sales, deadline: 6.5.hours.from_now) }

    before { auction }

    it 'calls Notifications::Creator with the auction' do
      broadcaster.call
      expect(Notifications::Creator).to have_received(:call).with(notifiable: auction, kind: :auction_sales_ddl)
    end
  end

  # An auction dated only a couple of hours out would fall straight through a 7..6 hour window and
  # be notified never, so the lead time is a threshold: anything closer than it still fires.
  context 'when the deadline is much closer than the lead time' do
    let(:auction) { create(:auction, league: league, status: :sales, deadline: 30.minutes.from_now) }

    before { auction }

    it 'still calls Notifications::Creator' do
      broadcaster.call
      expect(Notifications::Creator).to have_received(:call).with(notifiable: auction, kind: :auction_sales_ddl)
    end
  end

  # The old code had no upper bound and kept notifying a window that had already closed.
  context 'when the deadline has passed' do
    before { create(:auction, league: league, status: :sales, deadline: 1.hour.ago) }

    it 'does not call Notifications::Creator' do
      broadcaster.call
      expect(Notifications::Creator).not_to have_received(:call)
    end
  end

  context 'when league is not active' do
    let(:inactive_league) { create(:league) }

    before { create(:auction, league: inactive_league, status: :sales, deadline: 6.hours.from_now) }

    it 'does not call Notifications::Creator' do
      broadcaster.call
      expect(Notifications::Creator).not_to have_received(:call)
    end
  end
end
