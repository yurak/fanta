module Api
  class AuctionsController < Api::ApplicationController
    include AuctionsHelper

    DROPPING_WINDOW = 5.days

    skip_before_action :authenticate_user!, only: %i[index]

    def index
      return not_found unless league

      render json: { data: { auctions: auctions.map { |auction| auction_entry(auction) } } }
    end

    private

    def league
      return @league if defined?(@league)

      @league = League.find_by(id: params[:league_id])
    end

    def auctions
      league.auctions.includes(:auction_rounds, :transfers).to_a.reverse
    end

    def auction_entry(auction)
      { hidden: upcoming?(auction), rows: rows(auction) }
    end

    def upcoming?(auction)
      !auction.primary? && auction.deadline.blank?
    end

    def rows(auction)
      rows = [main_row(auction)]
      rows << dropping_row(auction) if !auction.primary? && auction.deadline
      rows
    end

    def main_row(auction)
      status = auction_status(auction)
      count = auction.transfers.incoming.count

      base_row(auction).merge(
        kind: 'main',
        href: auction_link(auction),
        icon: t("auction.index.icon.initial_#{auction.initial?}"),
        icon_active: auction.live? || auction.blind_bids?,
        title: auction.primary? ? t('auction.index.initial_title') : t('auction.index.intermediate_title', number: auction.number),
        transfers: transfers_text(auction, count),
        transfers_count: count,
        transfers_status: status,
        status: status,
        status_text: t("auction.index.status.#{status}"),
        status_icon: status_icon(status),
        date: auction_dates(auction, current_user),
        rounds_started_at: rounds_period(auction).first&.iso8601,
        rounds_finished_at: rounds_period(auction).last&.iso8601
      )
    end

    def dropping_row(auction)
      status = auction_dropping_status(auction)
      count = auction.transfers.all_out.count

      base_row(auction).merge(
        kind: 'dropping',
        href: dropping_link(auction),
        icon: t('auction.index.icon.dropping'),
        icon_active: auction.sales?,
        title: t('auction.index.dropping_title'),
        title_status: status,
        transfers: transfers_text(auction, count),
        transfers_count: count,
        status: status,
        status_text: t("auction.index.status.#{status}"),
        status_icon: status_icon(status),
        date: dropping_date(auction),
        drops_started_at: (auction.deadline - DROPPING_WINDOW).iso8601
      )
    end

    def base_row(auction)
      {
        auction_id: auction.id,
        number: auction.number,
        item_status: auction.status,
        title_status: nil,
        transfers_status: nil,
        deadline: auction.deadline&.iso8601,
        base_date: auction.base_date,
        arrow_icon: helpers.image_path('icons/arrow_right_link.svg')
      }
    end

    def rounds_period(auction)
      @rounds_period ||= {}
      @rounds_period[auction.id] ||= begin
        stamps = auction.auction_rounds.map(&:created_at) + auction.auction_rounds.map(&:updated_at)

        stamps.minmax
      end
    end

    def transfers_text(auction, count)
      auction.initial? || auction.sales? ? '-' : "🔄 #{count}"
    end

    def status_icon(status)
      helpers.image_path("icons/auctions/#{status}.svg")
    end

    def dropping_date(auction)
      return auction_local_time(auction.deadline, current_user) if auction.sales?

      "#{(auction.deadline - DROPPING_WINDOW)&.strftime('%b %e')} - #{auction.deadline&.strftime('%b %e, %Y')}"
    end
  end
end
