class PlayerAbsence < ApplicationRecord
  belongs_to :player

  enum :kind, { other: 0, injury: 1, suspension: 2 }
end
