class TeamTransferSerializer < ActiveModel::Serializer
  attributes :id
  attributes :status
  attributes :price
  attributes :player

  def player
    player = object.player

    {
      id: player.id,
      name: player.name,
      first_name: player.first_name,
      avatar_path: player.avatar_path,
      kit_path: player.kit_path,
      position_classic_arr: player.positions.map { |position| Slot::POS_MAPPING[position.name] },
      position_ital_arr: player.positions.map(&:name),
      club: ClubSerializer.new(player.club)
    }
  end
end
