module Api
  class AuditEventsController < ApplicationController
    def index
      events = AuditEvent.for_request(params[:feature_request_id])
      render json: events
    end
  end
end
