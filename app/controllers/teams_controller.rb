class TeamsController < ApplicationController
  respond_to :html, :json

  helper_method :team, :transfers_league, :assistant_available?

  def show
    preload_team_show_associations
    respond_to do |format|
      format.html
      format.json { render json: team.players.to_json }
    end
  end

  def edit
    redirect_to user_path(current_user) unless team_of_user?
  end

  def create
    return redirect_to auction_bid_path(current_join.auction_bid) if current_join

    if existing_team_id.present?
      join_with_existing_team
    else
      join_with_new_team
    end
  end

  def update
    if !team_of_user? || team.update(update_params)
      redirect_to user_path(current_user)
    else
      render :edit
    end
  end

  private

  def transfers_league
    return @transfers_league if defined?(@transfers_league)

    wanted = params[:transfers_league].presence&.to_i
    @transfers_league = team.transfer_leagues.find { |l| l.id == wanted } || team.league
  end

  def team
    @team ||= Team.includes(
      players: [:positions, { club: :tournament }],
      transfers: { player: %i[positions club] },
      league: %i[teams tours]
    ).find(params.expect(:id))
  end

  def assistant_available?
    return @assistant_available if defined?(@assistant_available)

    @assistant_available = team.assistant_available_for?(current_user)
  end

  def preload_team_show_associations
    matches = team.league_matches.to_a
    ActiveRecord::Associations::Preloader.new(records: matches, associations: %i[host guest]).call
    ActiveRecord::Associations::Preloader.new(records: matches.map(&:tour).compact.uniq, associations: :tournament_round).call
    ActiveRecord::Associations::Preloader.new(records: [team.next_match].compact, associations: %i[host guest]).call
    ActiveRecord::Associations::Preloader.new(records: team.league_lineups.to_a, associations: :tour).call
    return unless assistant_available?

    ActiveRecord::Associations::Preloader.new(records: team.players.to_a, associations: :player_absences).call
  end

  def team_of_user?
    return false unless team.user

    team.user == current_user
  end

  def join_with_new_team
    team = Team.new(create_params)
    if team.save
      bid = create_join_records(team)
      if bid.nil?
        team.destroy
        return redirect_to joins_path, alert: flash[:alert]
      end
      redirect_to auction_bid_path(bid)
    else
      redirect_to joins_path, alert: team.errors.full_messages.join(', ')
    end
  end

  def join_with_existing_team
    team = current_user.teams.find_by(id: existing_team_id)
    return redirect_to joins_path, alert: t('join.team_not_found') unless team

    bid = create_join_records(team)
    return redirect_to joins_path, alert: flash[:alert] if bid.nil?

    redirect_to auction_bid_path(bid)
  end

  def current_join
    return @current_join if defined?(@current_join)

    @current_join = Join.current_season.find_by(user: current_user, tournament_id: join_tournament_id)
  end

  def create_join_records(team)
    tournament = Tournament.find(join_tournament_id)
    ActiveRecord::Base.transaction do
      bid = team.auction_bids.create!(auction_round_id: nil, status: :initial)
      Team::JOIN_SLOTS.times { bid.player_bids.create! }
      Join.create!(user: current_user, tournament: tournament, team: team, auction_bid: bid, status: :initial)
      bid
    end
  rescue ActiveRecord::RecordInvalid => e
    flash[:alert] = e.message
    nil
  rescue ActiveRecord::RecordNotUnique
    flash[:alert] = t('join.already_applied')
    nil
  end

  def create_params
    input_params.except(:team_id).merge(
      code: input_params[:code]&.upcase,
      name: generate_name,
      user_id: current_user.id
    )
  end

  def generate_name
    Team.generate_name(input_params[:human_name], current_user.id, join_tournament)
  end

  def join_tournament
    Tournament.find_by(id: join_tournament_id)
  end

  def update_params
    input_params.merge(code: input_params[:code]&.upcase)
  end

  def join_tournament_id
    input_params[:tournament_id]
  end

  def existing_team_id
    input_params[:team_id]
  end

  def input_params
    params.expect(team: %i[code human_name logo_url tournament_id team_id])
  end
end
