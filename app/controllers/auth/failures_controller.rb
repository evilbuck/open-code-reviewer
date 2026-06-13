module Auth
  class FailuresController < ApplicationController
    skip_before_action :authenticate_via_basic!, raise: false

    def failure
      message  = params[:message].presence || "unknown"
      strategy = request.env.dig("omniauth.error.strategy", :name).presence ||
                 "github"
      flash[:alert] = "Could not sign in with #{strategy.titleize}: " \
                      "#{message.tr('_', ' ')}."
      redirect_to repositories_path
    end
  end
end
