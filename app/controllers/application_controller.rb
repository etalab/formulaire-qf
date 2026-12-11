class ApplicationController < ActionController::Base
  before_action :set_up_current_data, :set_up_browser_title

  private

  def reset_session_for_next_person
    reset_session
    session["portals"] = {Current.collectivity.siret => {"redirect_uri" => Current.redirect_uri}} if Current.redirect_uri
  end

  def set_up_current_data
    SetupCurrentData.call(session: session, params: params)
  end

  def set_up_browser_title
    default_title = t("layout.title")
    @browser_title = t("#{controller_name}.#{action_name}.browser_title", collectivity_name: Current.collectivity.try(:name), default: default_title)

    if @browser_title != default_title
      @browser_title = "#{@browser_title} | #{default_title}"
    end
  end
end
