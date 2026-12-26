require "open3"

class HubEE::Api::EncryptedDetails
  RECIPIENTS = Rails.root.join("config/gpg/recipients")
  TIMEOUT_SECONDS = "5"
  TIMED_OUT = 124
  RESPONSE_BODY_BYTES = 4096

  class GpgFailed < StandardError
  end

  class GpgTimedOut < StandardError
  end

  def initialize(request:, response:)
    @request = request
    @response = response
  end

  def to_s
    Dir.mktmpdir("hubee-gpg") { |home| encrypt(details.to_json, home:) }
  rescue => e
    "[not sent: encryption failed: #{e.class}]"
  end

  private

  attr_reader :request, :response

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

  def encrypt(text, home:)
    block, status = Open3.capture2("timeout", TIMEOUT_SECONDS, "gpg", "--homedir", home, "--batch", "--no-tty", "--armor", "--encrypt", *recipient_files, stdin_data: text, err: File::NULL)
    raise GpgTimedOut if status.exitstatus == TIMED_OUT
    raise GpgFailed unless status.success?

    block
  end
end
