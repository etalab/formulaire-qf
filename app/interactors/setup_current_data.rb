class SetupCurrentData < BaseInteractor
  def call
    Current.pivot_identity = pivot_identity
    Current.original_pivot_identity = original_pivot_identity
    Current.quotient_familial = quotient_familial
    Current.collectivity = collectivity
    Current.user = user
    Current.external_id = external_id
    Current.redirect_uri = redirect_uri
    Current.shipment_key = context.session["shipment_key"]
  end

  private

  def external_id
    portal["external_id"]
  end

  def redirect_uri
    value = portal["redirect_uri"]
    uri = URI.parse(value.to_s)
    value if uri.is_a?(URI::HTTP) && Settings.portal_hosts.include?(uri.host&.downcase)
  rescue URI::InvalidURIError
    nil
  end

  def portal
    PortalSession.new(context.session).read(collectivity.siret)
  end

  def pivot_identity
    PivotIdentity.new(**FranceConnect::IdentityMapper.normalize(session_raw_info))
  end

  def original_pivot_identity
    session_raw_info.slice("birthcountry", "birthdate", "birthplace", "family_name", "given_name", "gender")
  end

  def quotient_familial
    context.session.fetch("quotient_familial", {}).fetch(collectivity.siret, {})
  end

  def collectivity
    siret = context.params.fetch(:collectivity_id, context.session.fetch("siret", ""))
    @collectivity ||= Collectivity.find_by(siret: siret) || Collectivity.new
  end

  def session_raw_info
    context.session.fetch("raw_info", {})
  end

  def user
    User.new(**FranceConnect::AuthMapper.normalize(session_raw_info).merge(access_token: context.session[:france_connect_token]))
  end
end
