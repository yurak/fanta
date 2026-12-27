module TelegramBot
  # The notifiable is a JoinPayment.
  class JoinPaidNotifier < TelegramBot::Auction::AuctionNotifier
    private

    def message
      join = notifiable.join_charge.join

      html_message(
        'telegram.notifier.join.paid',
        locale: locale,
        icon: join.tournament.icon,
        tournament_name: join.tournament.name,
        team_name: team.human_name,
        amount: ApplicationController.helpers.hryvnias(notifiable.amount),
        url: Rails.application.routes.url_helpers.join_url(join),
        code: join.tournament.code
      )
    end
  end
end
