require "rails_helper"

RSpec.describe RiskClassifier do
  describe ".classify" do
    context "with high-risk signals" do
      let(:spec) do
        {
          title: "Update user authentication flow",
          business_goal: "Improve security",
          user_story: "As an admin, I want to change the auth permission model for teachers",
          acceptance_criteria: ["New permission roles are enforced"],
          autonomy_level: "autonomous_bounded"
        }
      end

      it "classifies as high risk" do
        result = described_class.classify(spec)
        expect(result.risk_level).to eq("high")
        expect(result.autonomy_mode).to eq("plan_only")
        expect(result.reasons).to include(a_string_matching(/High-risk/))
      end
    end

    context "with medium-risk signals" do
      let(:spec) do
        {
          title: "Add email notification for trial expiry",
          business_goal: "Reduce churn by notifying users",
          user_story: "As a student, I want an email notification before my trial expires so I can subscribe",
          acceptance_criteria: ["Student receives email 3 days before expiry"],
          autonomy_level: "plan_then_code"
        }
      end

      it "classifies as medium risk" do
        result = described_class.classify(spec)
        expect(result.risk_level).to eq("medium")
        expect(result.autonomy_mode).to eq("plan_then_code")
      end
    end

    context "with low-risk signals" do
      let(:spec) do
        {
          title: "Fix typo on dashboard label",
          business_goal: "Correct wording on report page",
          user_story: "As an admin, I want the label to say Active Teachers instead of Actve Teachers",
          acceptance_criteria: ["Label reads Active Teachers"],
          autonomy_level: "autonomous_bounded"
        }
      end

      it "classifies as low risk with autonomous mode" do
        result = described_class.classify(spec)
        expect(result.risk_level).to eq("low")
        expect(result.autonomy_mode).to eq("autonomous_bounded")
      end
    end

    context "with incomplete spec" do
      let(:spec) do
        {
          title: "Something vague",
          business_goal: "Unclear",
          user_story: "",
          acceptance_criteria: [],
          autonomy_level: "autonomous_bounded"
        }
      end

      it "flags clarification needed" do
        result = described_class.classify(spec)
        expect(result.clarification_needed).to be true
        expect(result.complete).to be false
        expect(result.reasons).to include("Missing acceptance criteria")
        expect(result.reasons).to include("Missing or insufficient user story")
      end
    end

    context "when requester requests plan_only" do
      let(:spec) do
        {
          title: "Fix typo on dashboard",
          business_goal: "Correct text",
          user_story: "As an admin, I want the label to be correct on the dashboard page",
          acceptance_criteria: ["Label is correct"],
          autonomy_level: "plan_only"
        }
      end

      it "overrides to plan_only regardless of risk" do
        result = described_class.classify(spec)
        expect(result.autonomy_mode).to eq("plan_only")
      end
    end
  end
end
