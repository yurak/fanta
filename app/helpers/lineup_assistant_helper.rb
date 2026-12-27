module LineupAssistantHelper
  def assistant_absentees(team, tour)
    team.players.uniq.sort_by(&:position_sequence_number).filter_map do |player|
      absence = player.current_absence(tour.tournament_round.tournament_id)
      [player, absence] if absence
    end
  end

  def assistant_availability_known?(checked_at)
    checked_at.present? && checked_at >= PlayerAbsence::ACTUAL_FOR.ago
  end

  def assistant_lineup_players(questions)
    Player.where(id: questions.flat_map { |question| question.lineup.pluck('player_id') }).index_by(&:id)
  end
end
