class ErrorsController < ApplicationController
  def auth_failure
    @message = params[:message]

    Sentry.capture_message("Authentication failure #{@message}", extra: {message: @message})
  end

  def show
    @status = request.path_info.delete_prefix("/").to_i
    @collectivity = Current.collectivity if Current.collectivity.persisted?
    @browser_title = "#{t(".#{@status}.title")} | #{t("layout.title")}"

    render status: @status, formats: :html
  end
end
