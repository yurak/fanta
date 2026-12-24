FactoryBot.define do
  factory :join_payment do
    join_charge
    sequence(:invoice_id) { |i| "invoice#{i}" }
    page_url { "https://pay.mbnk.biz/#{invoice_id}" }
    amount { join_charge.amount }
    expires_at { 1.day.from_now }
  end
end
