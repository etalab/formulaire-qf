class ErrorsController < ApplicationController
  def auth_failure
    @message = params[:message]

    Sentry.capture_message("Authentication failure #{@message}", extra: {message: @message})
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
