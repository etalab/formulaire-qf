class StoreParentInSession < BaseInteractor
  def call
    context.session["parent"] = {
      "raw_info" => context.raw_info,
      "quotient_familial" => {context.siret => context.quotient_familial},
      "shipment_key" => SecureRandom.uuid,
    }
  end
end
