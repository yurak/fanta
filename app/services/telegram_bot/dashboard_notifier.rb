# frozen_string_literal: true

module TelegramBot
  class DashboardNotifier < ApplicationService
    include TelegramBot::HtmlMessage
    include TelegramBot::Recipient

    LINEUP_SET = '✅'
    LINEUP_MISSING = '❌'
    TIME_FORMAT = '%d.%m %H:%M'

    def initialize(user)
      @user = user
    end

    def call
      body = text
      return false unless body

      send_html(user, body)
      true
    end

    def text
      return nil if rows.empty?

      message
    end

    private

    attr_reader :user

    def rows
      @rows ||= ::Managers::Dashboard.call(user)
    end

    def message
      blocks = rows.map { |row| block_for(row) }

      [
        html_message('telegram.notifier.dashboard.header', locale: locale, time_zone: time_zone),
        '',
        blocks.join("\n\n"),
        '',
        '#dashboard'
      ].join("\n")
    end

    def block_for(row)
      [league_line(row), *row.tours.map { |entry| tour_line(entry) }, auction_line(row)].compact.join("\n")
    end

    def league_line(row)
      html_message(
        'telegram.notifier.dashboard.league',
        locale: locale,
        icon: row.league.tournament.icon,
        league_name: row.league.division_with_name,
        team_name: row.team.human_name.presence || row.team.name
      )
    end

    def tour_line(entry)
      case entry.state
      when :open
        tour_message(entry, 'tour_open', deadline: local_time(entry.deadline), lineup: lineup_icon(entry))
      when :in_play, :postponed then tour_message(entry, 'tour_in_play', lineup: lineup_icon(entry))
      when :upcoming then tour_message(entry, 'tour_upcoming', deadline: local_time(entry.deadline))
      when :finished then html_message('telegram.notifier.dashboard.tour_finished', locale: locale)
      end
    end

    def tour_message(entry, key, **values)
      html_message(
        "telegram.notifier.dashboard.#{key}",
        locale: locale,
        number: entry.tour.number,
        url: routes.tour_url(entry.tour),
        **values
      )
    end

    def lineup_icon(entry)
      entry.lineup_set ? LINEUP_SET : LINEUP_MISSING
    end

    def auction_line(row)
      case row.auction_state
      when :sales
        auction_message(row, 'auction_sales', url: sales_url(row.auction), deadline: local_time(row.auction_deadline))
      when :bids then bids_line(row)
      when :live then auction_message(row, 'auction_live', url: routes.league_auction_url(row.league, row.auction))
      when :upcoming then upcoming_auction_line(row)
      end
    end

    def bids_line(row)
      return auction_message(row, 'auction_bids_pending', url: auction_url(row)) unless row.auction_round

      auction_message(
        row, 'auction_bids',
        url: routes.auction_round_url(row.auction_round),
        round_number: row.auction_round.number,
        deadline: local_time(row.auction_deadline)
      )
    end

    def upcoming_auction_line(row)
      date = local_time(row.auction_deadline) || row.auction_month
      return nil unless date

      auction_message(row, 'auction_upcoming', url: auction_url(row), date: date)
    end

    def auction_message(row, key, **values)
      html_message(
        "telegram.notifier.dashboard.#{key}", locale: locale, auction_number: row.auction.number, **values
      )
    end

    def auction_url(row)
      routes.league_auction_url(row.league, row.auction)
    end

    def sales_url(auction)
      routes.sales_league_auction_url(auction.league, auction)
    end

    def local_time(time)
      return nil unless time

      user.local_time(time, TIME_FORMAT)
    end

    def routes
      Rails.application.routes.url_helpers
    end
  end
end
