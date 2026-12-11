class ErrorsController < ApplicationController
  AUTH_FAILURE_REASONS = %w[access_denied csrf_detected].freeze
  KNOWN_FAILURE_CODES = %w[
    access_denied
    csrf_detected
    timeout
    failed_to_connect
    invalid_jwt_algorithm
    invalid_jwt_key
    missing_code
    authenticity_error
  ].freeze

  def auth_failure
    message = params[:message]
    @reason = AUTH_FAILURE_REASONS.include?(message) ? message : "other"

    code = KNOWN_FAILURE_CODES.include?(message) ? message : "unknown"

    Sentry.capture_message(
      "Authentication failure #{code}",
      extra: {message:},
      tags: {failure_message: message.to_s.first(200)}
    )
  end

  def show
    @status = request.path_info.delete_prefix("/").to_i
    @copy = copy_for(@status)
    @collectivity = Current.collectivity if Current.collectivity.persisted?
    @browser_title = "#{t(".#{@copy}.title")} | #{t("layout.title")}"

    render status: @status, formats: :html
  end

  private

  def copy_for(status)
    return 422 if status == 422

    (status < 500) ? 404 : 500
  end
end
