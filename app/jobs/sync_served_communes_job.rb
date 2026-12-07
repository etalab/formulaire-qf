class SyncServedCommunesJob < ApplicationJob
  queue_as :default

  def perform(collectivity = nil)
    ServedCommune.sync(GeoApi::Api.new.communes, collectivity ? [collectivity] : Collectivity.all)
  end
end
