class CollectivitiesController < ApplicationController
  before_action :set_collectivity, only: %i[select show no_france_connect]
  before_action :move_params_to_session, only: :show

  def index
    @query = params[:q].to_s.strip
    return if ServedCommune.normalize(@query).length < 2

    @results = Collectivity.active.search(@query).to_a
    @browser_title = "#{t(".results", count: @results.size, query: @query)} | #{@browser_title}"
  end

  def show
    @qr_code_url = simple_collectivity_url(@collectivity.siret)
    qrcode = RQRCode::QRCode.new(@qr_code_url)

    @qr_code = Base64.strict_encode64(qrcode.as_png(
      border_modules: 0,
      fill: :white,
      size: 480
    ).to_s)
  end

  def no_france_connect
  end

  def select
    redirect_to collectivity_path(@collectivity.siret)
  end

  private

  def move_params_to_session
    PortalSession.new(session).write(@collectivity.siret, params)
    session[:siret] = @collectivity.siret
    SetupCurrentData.call(session: session, params: params)
  end

  def set_collectivity
    # rubocop:disable Rails/StrongParametersExpect -- id may be absent here (the "select" action is reached from the form's submit with no collectivity chosen); params.expect would raise ParameterMissing instead of letting find_by! raise the rescued RecordNotFound
    @collectivity = CollectivityDecorator.new(Collectivity.active.find_by!(siret: params[:id]))
    # rubocop:enable Rails/StrongParametersExpect
  rescue ActiveRecord::RecordNotFound
    flash[:error] = {
      title: t(".not_found_error.title"),
      text: t(".not_found_error.text", siret: params[:id]),
    }

    redirect_to collectivities_path
  end
end
