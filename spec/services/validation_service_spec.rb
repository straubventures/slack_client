require "rails_helper"

RSpec.describe ValidationService do
  describe ".check_guardrails" do
    let(:policy) do
      OpenStruct.new(
        max_files_changed: 5,
        forbidden_directories: ["config/", "db/migrate/"],
        forbidden_file_patterns: ["*.env", "Dockerfile"],
        approval_required_patterns: ["app/models/user.rb"]
      )
    end

    context "when within limits" do
      let(:response) do
        { parsed: { "files_to_change" => ["app/views/admin/index.html.erb", "app/controllers/admin_controller.rb"] } }
      end

      it "passes" do
        result = described_class.check_guardrails(response, policy)
        expect(result[:passed]).to be true
        expect(result[:violations]).to be_empty
      end
    end

    context "when too many files" do
      let(:response) do
        { parsed: { "files_to_change" => (1..10).map { |i| "app/file#{i}.rb" } } }
      end

      it "fails with violation" do
        result = described_class.check_guardrails(response, policy)
        expect(result[:passed]).to be false
        expect(result[:violations].first).to match(/Too many files/)
      end
    end

    context "when touching forbidden directory" do
      let(:response) do
        { parsed: { "files_to_change" => ["config/secrets.yml"] } }
      end

      it "fails with violation" do
        result = described_class.check_guardrails(response, policy)
        expect(result[:passed]).to be false
        expect(result[:violations].first).to match(/forbidden directory/)
      end
    end

    context "when touching approval-required file" do
      let(:response) do
        { parsed: { "files_to_change" => ["app/models/user.rb"] } }
      end

      it "passes but flags approval needed" do
        result = described_class.check_guardrails(response, policy)
        expect(result[:passed]).to be true
        expect(result[:needs_approval]).not_to be_empty
      end
    end
  end
end
