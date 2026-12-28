module Teams
  class TransferGroups < ApplicationService
    Group = Struct.new(:auction, :date, :transfers, keyword_init: true)

    def initialize(team, league_id = nil)
      @team = team
      @league_id = league_id.presence || team.league_id
    end

    def call
      team.transfers_by_auction(league_id).map do |auction, transfers|
        Group.new(auction: auction, date: transfers.first&.created_at, transfers: transfers)
      end
    end

    private

    attr_reader :team, :league_id
  end
end
