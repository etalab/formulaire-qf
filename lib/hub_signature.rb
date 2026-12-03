require "openssl"

class HubSignature
  attr_reader :value, :body

  def initialize(value, body)
    @value = value
    @body = body
  end

  def valid?
    value.present? &&
      Rack::Utils.secure_compare(value, compute_signature)
  end

  def compute_signature
    "sha256=#{OpenSSL::HMAC.hexdigest(OpenSSL::Digest.new("sha256"), verify_token, body)}"
  end

  private

  def verify_token
    Settings.credentials.webhook_verify_token.presence || raise(KeyError, ":webhook_verify_token is blank")
  end
end
