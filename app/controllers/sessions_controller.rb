class SessionsController < ApplicationController
  def create
    siret = Current.collectivity.siret
    result = OpenParentSession.call(session:, siret:, raw_info: omniauth["extra"]["raw_info"], access_token: omniauth["credentials"]["token"])

    if result.success?
      end_france_connect_session(return_to: collectivity_new_shipment_path(siret))
    else
      reset_session_for_next_person
      flash[:error] = {
        title: t("shipments.qf_v2_error.title"),
        text: t("shipments.qf_v2_error.text", message: result.message),
        report_sent: result.report_sent,
      }
      end_france_connect_session(return_to: collectivity_shipment_error_path(siret))
    end
  end

  def destroy
    reset_session
    redirect_to root_path
  end

  def fc_callback
    session.delete("return_to")
    redirect_to Current.return_to || root_path
  end

  private

  def omniauth
    request.env["omniauth.auth"]
  end

  def end_france_connect_session(return_to:)
    session["return_to"] = return_to
    url = "https://#{Settings.france_connect.host}/api/v2/session/end?id_token_hint=#{omniauth["credentials"]["id_token"]}&post_logout_redirect_uri=#{fc_logout_callback_url}&state=#{params[:state]}"

    redirect_to url, allow_other_host: true
  end
end
