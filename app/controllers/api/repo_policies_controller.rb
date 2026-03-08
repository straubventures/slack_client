module Api
  class RepoPoliciesController < ApplicationController
    def index
      render json: RepoPolicy.active.order(:repo_name)
    end

    def show
      render json: RepoPolicy.find(params[:id])
    end

    def create
      policy = RepoPolicy.create!(policy_params)
      render json: policy, status: :created
    end

    def update
      policy = RepoPolicy.find(params[:id])
      policy.update!(policy_params)
      render json: policy
    end

    private

    def policy_params
      params.require(:repo_policy).permit(
        :repo_name, :github_org, :default_branch,
        :test_command, :lint_command, :typecheck_command,
        :max_files_changed, :max_lines_changed, :active,
        allowed_directories: [], forbidden_directories: [],
        forbidden_file_patterns: [], approval_required_patterns: []
      )
    end
  end
end
