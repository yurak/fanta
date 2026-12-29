class TeamTransferGroupSerializer < ActiveModel::Serializer
  attributes :auction_id
  attributes :auction_number
  attributes :date
  attributes :transfers

  delegate :date, to: :object

  def auction_id
    object.auction&.id
  end

  def auction_number
    object.auction&.number
  end

  def transfers
    object.transfers.map { |transfer| TeamTransferSerializer.new(transfer) }
  end
end
