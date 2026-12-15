class Current < ActiveSupport::CurrentAttributes
  attribute :pivot_identity,
    :original_pivot_identity,
    :quotient_familial,
    :collectivity,
    :user,
    :portals,
    :external_id,
    :redirect_uri,
    :shipment_key,
    :return_to
end
