FactoryBot.define do
  factory :feature_run do
    feature_request
    status { "pending" }
    started_at { Time.current }
  end
end
