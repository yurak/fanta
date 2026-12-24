FactoryBot.define do
  factory :join_charge do
    join factory: %i[join pending]
    base_amount { 60_000 }
    amount { 60_000 }

    trait :paid do
      status { :paid }
      paid_at { Time.current }
    end

    trait :paid_manually do
      paid
      paid_manually { true }
    end
  end
end
