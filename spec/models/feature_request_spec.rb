require "rails_helper"

RSpec.describe FeatureRequest, type: :model do
  describe "validations" do
    it { should validate_presence_of(:title) }
    it { should validate_presence_of(:requester_name) }
    it { should validate_presence_of(:requester_slack_id) }
    it { should validate_presence_of(:target_repo) }
    it { should validate_inclusion_of(:status).in_array(FeatureRequest::STATUSES) }
    it { should validate_inclusion_of(:priority).in_array(FeatureRequest::PRIORITIES) }
  end

  describe "associations" do
    it { should have_many(:feature_runs).dependent(:destroy) }
    it { should have_many(:audit_events).dependent(:nullify) }
  end

  describe "#assign_display_id" do
    it "assigns FEAT-001 for the first request" do
      fr = create(:feature_request)
      expect(fr.display_id).to eq("FEAT-001")
    end

    it "increments the display_id" do
      create(:feature_request)
      fr2 = create(:feature_request)
      expect(fr2.display_id).to eq("FEAT-002")
    end
  end

  describe "#to_feature_spec" do
    it "returns a hash with expected keys" do
      fr = build(:feature_request, display_id: "FEAT-042")
      spec = fr.to_feature_spec

      expect(spec[:id]).to eq("FEAT-042")
      expect(spec[:repo]).to eq("awsom_student")
      expect(spec[:acceptance_criteria]).to be_an(Array)
    end
  end

  describe "#transition_to!" do
    it "updates the status" do
      fr = create(:feature_request)
      fr.transition_to!("analyzing")
      expect(fr.reload.status).to eq("analyzing")
    end
  end
end
