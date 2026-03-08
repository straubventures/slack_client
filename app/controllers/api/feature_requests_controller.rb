module Api
  class FeatureRequestsController < ApplicationController
    def index
      requests = FeatureRequest.order(created_at: :desc).limit(50)
      render json: requests
    end

    def show
      request = FeatureRequest.find(params[:id])
      render json: request.as_json(include: { feature_runs: { only: %i[id status branch_name pr_url created_at] } })
    end
  end
end
