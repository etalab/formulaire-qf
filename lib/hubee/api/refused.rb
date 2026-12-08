class HubEE::Api::Refused < HubEE::Api::Error
  attr_reader :code

  def initialize(message, code:)
    super(message)
    @code = code
  end
end
