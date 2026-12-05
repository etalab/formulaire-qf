class CollectivityDecorator < SimpleDelegator
  def display_name
    "#{name} (#{departement})"
  end
end
