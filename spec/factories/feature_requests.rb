FactoryBot.define do
  factory :feature_request do
    sequence(:display_id) { |n| format("FEAT-%03d", n) }
    source { "slack" }
    requester_name { "Managing Director" }
    requester_slack_id { "U123456" }
    title { "Add teacher activity dashboard" }
    business_goal { "Track teacher engagement to prevent churn" }
    user_story { "As an admin, I want to see which teachers have been inactive so I can follow up" }
    acceptance_criteria { ["Admin can see inactive teachers", "Filterable by date range"] }
    priority { "medium" }
    target_repo { "awsom_student" }
    status { "received" }
    slack_channel_id { "C123456" }
    slack_thread_ts { "1234567890.123456" }

    trait :high_risk do
      title { "Update user authentication flow" }
      business_goal { "Improve security for student login" }
    end

    trait :low_risk do
      title { "Fix typo on dashboard label" }
      business_goal { "Correct wording on admin report page" }
      user_story { "As an admin, I want the label to say 'Active Teachers' instead of 'Actve Teachers'" }
      acceptance_criteria { ["Label reads 'Active Teachers'"] }
    end

    trait :incomplete do
      user_story { "" }
      acceptance_criteria { [] }
    end
  end
end
