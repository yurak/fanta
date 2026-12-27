class PlayerAbsence < ApplicationRecord
  ACTUAL_FOR = 3.days

  belongs_to :player
  belongs_to :tournament

  enum :kind, { other: 0, injury: 1, suspension: 2 }

  scope :current, -> { where(updated_at: ACTUAL_FOR.ago..) }

  def current?
    updated_at >= ACTUAL_FOR.ago
  end
end
