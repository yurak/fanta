module Api
  module Sofascore
    class MatchesController < Api::ApplicationController
      skip_before_action :authenticate_user!
      skip_forgery_protection

      before_action :authenticate_ingest!

      def index
        round = TournamentRound.find_by(id: params[:tournament_round_id])
        sofascore_ids = TournamentMatch.where(tournament_round_id: params[:tournament_round_id])
                                       .where.not(source_match_id: [nil, ''])
                                       .pluck(:source_match_id)

        render json: { data: sofascore_ids, round: round&.number,
                       ut_season: round&.tournament&.sofa_number.presence }
      end

      def create
        return render(json: { error: 'round_required' }, status: :bad_request) unless expected_round_id
        return render(json: { error: 'match_not_found' }, status: :not_found) unless match
        return render(json: moved_error, status: :conflict) unless match.tournament_round_id == expected_round_id

        match.update!(base_data: params[:base_data], lineups_data: params[:lineups_data], incidents_data: params[:incidents_data])
        Scores::Injectors::SofascoreMatch.call(match)

        render json: { status: 'ok', tournament_match_id: match.id }
      end

      private

      def match
        return @match if defined?(@match)

        @match = TournamentMatch.find_by(source_match_id: params[:sofascore_id].to_s.presence)
      end

      def expected_round_id
        @expected_round_id ||= params[:tournament_round_id].presence&.to_i
      end

      def moved_error
        { error: 'round_moved', expected_tournament_round_id: expected_round_id,
          tournament_round_id: match.tournament_round_id }
      end

      def authenticate_ingest!
        return if valid_token?

        render json: { error: 'unauthorized' }, status: :unauthorized
      end

      def valid_token?
        expected = ingest_token
        expected.present? &&
          ActiveSupport::SecurityUtils.secure_compare(request.headers['X-Ingest-Token'].to_s, expected)
      end

      def ingest_token
        Rails.application.credentials.sofascore_ingest_token.presence ||
          ENV['SOFASCORE_INGEST_TOKEN'].presence
      end
    end
  end
end
