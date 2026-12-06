class ApplicationController < ActionController::Base
  include Pagy::Method
  include Pundit::Authorization
  include TenantContext

  allow_browser versions: :modern

  after_action :verify_authorized
  after_action :verify_policy_scoped, if: -> { action_name == "index" }

  rescue_from Pundit::NotAuthorizedError, with: :forbidden
  rescue_from ActiveRecord::RecordNotFound, with: :not_found

  private

  def forbidden
    respond_to do |format|
      format.html { render "errors/forbidden", status: :forbidden, layout: "application" }
      format.turbo_stream { head :forbidden }
      format.any { head :forbidden }
    end
  end

  # Cross-tenant IDs and missing records look identical on purpose.
  def not_found
    respond_to do |format|
      format.html { render "errors/not_found", status: :not_found, layout: "application" }
      format.any { head :not_found }
    end
  end

  def toast(message, kind: :success)
    flash.now[kind == :success ? :notice : :alert] = message
  end
end
