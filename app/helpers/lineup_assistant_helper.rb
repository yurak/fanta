module LineupAssistantHelper
  def assistant_absentees(team)
    team.players.uniq.select { |player| player.player_absence&.current? }.sort_by(&:position_sequence_number)
  end

  def assistant_availability_known?(checked_at)
    checked_at.present? && checked_at >= PlayerAbsence::ACTUAL_FOR.ago
  end

  def assistant_lineup_players(questions)
    Player.where(id: questions.flat_map { |question| question.lineup.pluck('player_id') }).index_by(&:id)
  end
end
