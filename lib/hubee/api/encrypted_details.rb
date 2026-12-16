require "open3"

class HubEE::Api::EncryptedDetails
  RECIPIENTS = Rails.root.join("config/gpg/recipients")
  TIMEOUT_SECONDS = "5"
  TIMED_OUT = 124
  RESPONSE_BODY_BYTES = 4096

  class MissingSigningKey < StandardError
  end

  class GpgFailed < StandardError
  end

  class GpgTimedOut < StandardError
  end

  def initialize(request:, response:)
    @request = request
    @response = response
  end

  def to_s
    Dir.mktmpdir("hubee-gpg") do |home|
      gpg(home, "--import", stdin: signing_key)
      gpg(home, "--armor", "--sign", "--encrypt", "--trust-model", "always", *recipient_files, stdin: details.to_json)
    ensure
      Open3.capture2e("gpgconf", "--homedir", home, "--kill", "gpg-agent")
    end
  rescue => e
    "[not sent: encryption failed: #{e.class}]"
  end

  private

  attr_reader :request, :response

  def signing_key
    Settings.credentials.gpg_signing_key.presence || raise(MissingSigningKey)
  end

  def details
    {
      request_body: JSON.parse(request.body),
      response_code: response.code.to_i,
      response_body: response.body.to_s.byteslice(0, RESPONSE_BODY_BYTES).force_encoding(Encoding::UTF_8).scrub(""),
    }
  end

  def recipient_files
    Dir[RECIPIENTS.join("*.asc")].flat_map { |file| ["--recipient-file", file] }
  end

  def gpg(home, *args, stdin:)
    output, status = Open3.capture2("timeout", TIMEOUT_SECONDS, "gpg", "--homedir", home, "--batch", "--no-tty", *args, stdin_data: stdin, err: File::NULL)
    raise GpgTimedOut if status.exitstatus == TIMED_OUT
    raise GpgFailed unless status.success?

    output
  end
end
