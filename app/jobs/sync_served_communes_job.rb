class SyncServedCommunesJob < ApplicationJob
  queue_as :default

  def perform
    ServedCommune.sync(GeoApi::Api.new.communes)
  end
end
