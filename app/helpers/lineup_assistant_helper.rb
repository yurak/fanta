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

  def assistant_cost(cost)
    cost ? format('$%.4f', cost) : '—'
  end

  def assistant_duration(milliseconds)
    milliseconds.to_i.positive? ? t('teams.assistant.log.seconds', count: format('%.1f', milliseconds / 1000.0)) : '—'
  end

  def assistant_status(question)
    question.stale? ? 'failed' : question.status
  end

  # The squad travels as one line of JSON, which nobody can read.
  def assistant_prompt(prompt)
    prompt.sub(%r{(?<=<context>\n).*(?=\n</context>)}) { |json| assistant_json(json) }
  end

  def assistant_json(text)
    JSON.pretty_generate(JSON.parse(text))
  rescue JSON::ParserError
    text
  end

  def assistant_lineup_players(questions)
    Player.where(id: questions.flat_map { |question| question.lineup.pluck('player_id') }).index_by(&:id)
  end
end
