require "rails_helper"

RSpec.describe RequestNormalizer do
  describe ".from_slack" do
    let(:payload) do
      {
        "user" => { "id" => "U999", "name" => "Jane MD" },
        "view" => {
          "state" => {
            "values" => {
              "title_block" => { "feature_title" => { "value" => "Add teacher dashboard" } },
              "business_block" => { "business_goal" => { "value" => "Track teacher engagement" } },
              "story_block" => { "user_story" => { "value" => "As an admin, I want to see inactive teachers" } },
              "criteria_block" => { "acceptance_criteria" => { "value" => "- Shows inactive teachers\n- Filterable by date" } },
              "priority_block" => { "priority" => { "selected_option" => { "value" => "high" } } },
              "repo_block" => { "target_repo" => { "value" => "awsom_student" } },
              "service_block" => { "target_service" => { "value" => "" } },
              "links_block" => { "links" => { "value" => "https://example.com\nnot-a-link" } },
              "autonomy_block" => { "autonomy" => { "selected_option" => { "value" => "yes" } } }
            }
          }
        }
      }
    end

    subject(:result) { described_class.from_slack(payload) }

    it "extracts the requester info" do
      expect(result[:requester_name]).to eq("Jane MD")
      expect(result[:requester_slack_id]).to eq("U999")
    end

    it "extracts title and text fields" do
      expect(result[:title]).to eq("Add teacher dashboard")
      expect(result[:business_goal]).to eq("Track teacher engagement")
    end

    it "parses acceptance criteria as array" do
      expect(result[:acceptance_criteria]).to eq(["Shows inactive teachers", "Filterable by date"])
    end

    it "filters links to only URLs" do
      expect(result[:links]).to eq(["https://example.com"])
    end

    it "extracts priority and autonomy" do
      expect(result[:priority]).to eq("high")
      expect(result[:autonomy_requested]).to be true
    end

    it "sets status to received" do
      expect(result[:status]).to eq("received")
    end

    it "handles missing optional fields gracefully" do
      expect(result[:target_service]).to be_nil
    end
  end
end
