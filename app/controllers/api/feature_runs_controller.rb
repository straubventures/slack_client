module Api
  class FeatureRunsController < ApplicationController
    def index
      runs = FeatureRun.where(feature_request_id: params[:feature_request_id]).order(created_at: :desc)
      render json: runs
    end

    def show
      run = FeatureRun.find(params[:id])
      render json: run
    end
  end
end
