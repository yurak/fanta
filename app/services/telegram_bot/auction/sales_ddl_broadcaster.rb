# frozen_string_literal: true

module TelegramBot
  module Auction
    class SalesDdlBroadcaster < ApplicationService
      LEAD_TIME = 7.hours

      def call
        ::League.active.each do |league|
          auction = league.auctions.sales.last

          next unless auction
          next unless auction.deadline&.between?(Time.current, Time.current + LEAD_TIME)

          Notifications::Creator.call(notifiable: auction, kind: :auction_sales_ddl)
        end
      end
    end
  end
end
