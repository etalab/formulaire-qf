class HomeController < ApplicationController
  def index
  end

  def cgu_usagers
  end

  def cgu_administrations
  end

  def faq
  end

  def accessibilite
  end

  def statistics
    @collectivities_count = Collectivity.real.active.count
    @monthly_counts = Shipment.monthly_counts
  end
end
