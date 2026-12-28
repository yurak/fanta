module Api
  class TeamsController < ApplicationController
    skip_before_action :authenticate_user!, only: %i[index show matches transfers]

    respond_to :json

    helper_method :team

    def index
      teams = League.find_by(id: params[:league_id])&.teams&.order(:human_name) || []
      render json: { data: teams.map { |t| TeamSlimSerializer.new(t) } }
    end

    def show
      if team
        render json: { data: TeamSerializer.new(team) }
      else
        not_found
      end
    end

    def matches
      return not_found unless team

      render json: {
        data: Teams::MatchRows.call(team, params[:league_id]).map { |row| TeamMatchSerializer.new(row) }
      }
    end

    def transfers
      return not_found unless team

      render json: {
        data: Teams::TransferGroups.call(team, transfers_league_id)
                                   .map { |group| TeamTransferGroupSerializer.new(group) },
        meta: { league_id: transfers_league_id, leagues: transfer_leagues }
      }
    end

    private

    def transfers_league_id
      @transfers_league_id ||= params[:league_id].presence&.to_i || team.league_id
    end

    def transfer_leagues
      @transfer_leagues ||= team.transfer_leagues.map do |league|
        { id: league.id, name: league.name, season: season_label(league.season) }
      end
    end

    def season_label(season)
      season ? "#{season.start_year}-#{season.end_year}" : ''
    end

    def team
      return @team if defined?(@team)

      @team = Team.find_by(id: params[:id])
    end
  end
end
