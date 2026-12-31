class LineupsController < ApplicationController
  before_action :modules, only: %i[new edit]

  respond_to :html

  helper_method :lineup, :match_player, :modules, :team, :team_module, :tour

  def show
    preload_round_matches
  end

  def new
    redirect_to tour_path(tour) unless valid_conditions?

    @lineup = Lineup.new(team_module: team_module, tour: tour, team: team)
    build_match_players
  end

  def edit
    team_module
    preload_round_matches

    redirect_to tour_path(tour) unless editable?
  end

  def create
    path = tour_path(tour)

    if valid_conditions?
      if invalid_players?(Lineup.new(team_module: team_module, tour: tour, team: team).players_count)
        flash[:alert] = t('lineups.invalid_squad')
        log_rejected('invalid_squad', **lineup_context)
        path = new_team_lineup_path(team, team_module_id: params.dig(:lineup, :team_module_id), tour_id: tour.id)
      else
        recount_round_players_params
        @lineup = Lineup.new(lineup_params.merge(team: team))
        path = saved_lineup_path
      end
    else
      log_rejected(create_rejection, **lineup_context)
    end

    redirect_to path
  end

  def update
    unless editable?
      log_rejected(update_rejection, **lineup_context, lineup: lineup&.id)
      return redirect_to(saved_or_tour_path)
    end
    return reject_stale_form if stale_form?

    if invalid_players?(lineup.players_count)
      flash[:alert] = t('lineups.invalid_squad')
      log_rejected('invalid_squad', **lineup_context, lineup: lineup.id)
      redirect_to edit_team_lineup_path(team, lineup)
    else
      recount_round_players_params
      lineup.update(update_lineup_params.merge(last_edited_at: Time.current))
      redirect_to saved_or_tour_path
    end
  end

  def clone
    if team_of_user?
      team_lineups_cloner.call
    else
      log_rejected('foreign_team', **lineup_context)
    end

    redirect_to tour_path(tour)
  end

  def fanta_copy
    if team_of_user?
      Lineups::FantaCopier.call(lineup)
    else
      log_rejected('foreign_team', **lineup_context, lineup: lineup&.id)
    end

    redirect_to team_lineup_path(team, lineup)
  end

  private

  def saved_lineup_path
    unless @lineup.save
      log_rejected('save_failed', **lineup_context, errors: @lineup.errors.full_messages.join(';'))
      return new_team_lineup_path(team, team_module_id: @lineup.team_module_id, tour_id: @lineup.tour_id)
    end

    tour.fanta? ? team_lineup_path(team, @lineup) : tour_path(tour)
  end

  def create_rejection
    return 'foreign_team' unless team_of_user?
    return 'tour_closed' unless tour.set_lineup?

    'lineup_exists'
  end

  def update_rejection
    team_of_user? ? 'tour_closed' : 'foreign_team'
  end

  def lineup_context
    { team: team.id, tour: tour.id, tour_status: tour.status,
      deadline: tour.tournament_round&.deadline&.iso8601 }
  end

  def stale_form?
    submitted = params.dig(:lineup, :match_players_attributes)&.values.to_a.filter_map { |attrs| attrs[:id].presence }

    (submitted.map(&:to_s) - lineup.match_players.map { |match_player| match_player.id.to_s }).any?
  end

  def reject_stale_form
    flash[:alert] = t('lineups.stale_form')
    log_rejected('stale_form', **lineup_context, lineup: lineup.id)
    redirect_to edit_team_lineup_path(team, lineup, team_module_id: lineup.team_module_id)
  end

  def saved_or_tour_path
    tour.fanta? ? team_lineup_path(team, lineup) : tour_path(tour)
  end

  def team_lineups_cloner
    @team_lineups_cloner ||= Lineups::Cloner.new(team, tour)
  end

  def lineup_params
    params.expect(lineup: [:team_module_id, :tour_id, { match_players_attributes: {} }])
  end

  def update_lineup_params
    params.expect(lineup: [:team_module_id, { match_players_attributes: {} }])
  end

  def build_match_players
    @lineup.players_count.times { @lineup.match_players.build }
  end

  def recount_round_players_params
    match_players = params.dig(:lineup, :match_players_attributes)
    return if match_players.blank?

    match_players.each_value do |attrs|
      next if attrs[:round_player_id].blank?

      player = Player.find(attrs[:round_player_id])

      attrs[:round_player_id] = RoundPlayer.for_round(tour.tournament_round, player).id
    end
  end

  def lineup
    return @lineup if defined?(@lineup)

    @lineup = Lineup.includes(*lineup_includes).find_by(id: params[:id])
  end

  def lineup_includes
    player = [:national_team, :positions, { club: :tournament }]
    round_player = [:club, :tournament_round, { player: player }]
    [
      { tour: :tournament_round },
      { team: [:user, { league: :tournament }] },
      { team_module: :slots },
      { match_players: [:main_subs, { round_player: round_player }] }
    ]
  end

  def preload_round_matches
    return unless lineup

    t_rounds = (
      lineup.match_players.filter_map { |mp| mp.round_player&.tournament_round } +
      [lineup.tour&.tournament_round]
    ).compact.uniq(&:id)
    return if t_rounds.empty?

    ActiveRecord::Associations::Preloader.new(
      records: t_rounds,
      associations: [{ tournament_matches: %i[host_club guest_club] }, { national_matches: %i[host_team guest_team] }]
    ).call
  end

  def team
    @team ||= Team.find(params.expect(:team_id))
  end

  def team_module
    @team_module ||= TeamModule.find_by(id: params[:team_module_id]) || TeamModule.first
  end

  def tour
    @tour ||= lineup&.tour ||
      Tour.includes(tournament_round: { national_matches: %i[host_team guest_team] }).find(params[:tour_id] ||
      lineup_params[:tour_id])
  end

  def modules
    @modules ||= TeamModule.all
  end

  def team_of_user?
    return false unless team.user

    team.user == current_user
  end

  def valid_conditions?
    team_of_user? && tour.set_lineup? && !tour_lineup_exist?
  end

  def players_ids
    match_players = params.dig(:lineup, :match_players_attributes)
    return if match_players.blank?

    match_players.values.each_with_object([]) { |el, p_ids| p_ids << el[:round_player_id] }
  end

  def invalid_players?(required_count)
    Lineups::Validator.call(team, tour, players_ids, required_count).any?
  end

  def tour_lineup_exist?
    tour.lineups.find_by(team: team)
  end

  def editable?
    tour.set_lineup? && team_of_user?
  end
end
