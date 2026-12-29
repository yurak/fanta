class MatchPlayerSerializer < ActiveModel::Serializer
  COUNTS = %i[goals assists scored_penalty failed_penalty missed_goals missed_penalty
              caught_penalty conceded_penalty penalties_won own_goals saves].freeze

  attributes :id
  attributes :player
  attributes :kit_path
  attributes :positions
  attributes :player_positions
  attributes :status
  attributes :fixture
  attributes :score
  attributes :total_score
  attributes :subs_status
  attributes :slot
  attributes :bonuses

  delegate :id, :kit_path, :subs_status, to: :match_player

  attribute :position_malus do
    match_player.position_malus?
  end

  attribute :live do
    match_player.live?
  end

  def player
    {
      id: person.id,
      name: person.name,
      full_name: person.full_name_reverse,
      avatar_path: person.avatar_path,
      club_name: person.club&.name,
      national_team_name: person.national_team&.name
    }
  end

  def positions
    classic_positions(match_player.real_position_arr)
  end

  def player_positions
    classic_positions(person.positions.map(&:name))
  end

  def status
    return 'scored' if match_player.score.to_f.positive?
    return 'pending' if match_player.live? && match_player.round_player_in_squad?
    return 'absent' if match_player.live? || match_player.out_of_national_squad?
    return 'not_played' if played_round?

    'unspecified'
  end

  def fixture
    return if played_round? || object.fixture.nil?

    opponent = object.fixture.opponent

    { home: object.fixture.home, opponent: { id: opponent.id, code: opponent.code, name: opponent.name } }
  end

  def score
    match_player.score.to_f
  end

  def total_score
    match_player.total_score.to_f
  end

  def slot
    return unless object.slot

    { location: object.slot.location, positions: classic_positions(object.slot.positions) }
  end

  def bonuses
    counts = COUNTS.index_with { |name| match_player.public_send(name).to_i }

    counts.merge(
      yellow_card: match_player.yellow_card == true,
      red_card: match_player.red_card == true,
      cleansheet: match_player.cleansheet == true
    )
  end

  private

  def played_round?
    match_player.club_played_match? || match_player.another_tournament?
  end

  def classic_positions(positions)
    positions.map { |position| Slot::POS_MAPPING.fetch(position, position) }
  end

  def match_player
    object.match_player
  end

  def person
    @person ||= match_player.player
  end
end
