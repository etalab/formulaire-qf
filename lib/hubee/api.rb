require "uri"
require "net/http"
require "json"

class HubEE::Api
  ACTIVE_SUBSCRIPTIONS_LIMIT = 5000

  def self.session
    new
  end

  def active_subscriptions
    url = "#{Settings.hubee.base_url}/referential/v1/subscriptions"

    get(url, query_params: {maxResult: ACTIVE_SUBSCRIPTIONS_LIMIT, status: "Actif", processCode: "FormulaireQF"})
  end

  def close_case(case_id:, current_status:)
    response = create_event(case_id:, current_status:, new_status: "CLOSED")
    raise_unless_done(response, "the CLOSED event", "the case stays open")
  end

  def close_folder(folder_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/folders/#{folder_id}"

    response = patch(url, body: {"globalStatus" => "CLOSED"})
    raise_unless_done(response, "the folder close", "the folder stays open")
  end

  def create_folder(folder:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/folders"

    post(url, body: FolderMapper.normalize(folder.to_h), encrypt_details: true)
  end

  def delete_folder(folder_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/folders/#{folder_id}"

    delete(url)
  end

  def delete_notification(notification_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/notifications/#{notification_id}"

    response = delete(url)
    raise_unless_done(response, "the notification delete", "the notification stays in the queue")
  end

  def event(id:, case_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/cases/#{case_id}/events/#{id}"

    read(url, "event")
  end

  def mark_folder_complete(folder_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/folders/#{folder_id}"

    patch(url, body: {"globalStatus" => "HUBEE_COMPLETED"})
  end

  def notifications(items_count: 50)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/notifications"

    get(url, query_params: {maxResult: items_count})
  end

  def read_case(case_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/cases/#{case_id}"

    read(url, "case")
  end

  def update_event(id:, case_id:, status: "RECEIVED")
    url = "#{Settings.hubee.base_url}/teledossiers/v1/cases/#{case_id}/events/#{id}"

    patch(url, body: {"status" => status})
  end

  def upload_attachment(attachment:, folder_id:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/folders/#{folder_id}/attachments/#{attachment.id}"

    put(url, body: nil) do |request, body|
      request["Content-Type"] = "application/octet-stream"
      request["Authorization"] = "Bearer #{access_token}"
      request.body_stream = attachment.file
      request.content_length = attachment.file_size
    end
  end

  private

  def read(url, resource)
    response = get(url)
    return response.body if response.success? && response.body.is_a?(Hash)
    return if refusal?(response)

    raise Error, "HubEE answered the #{resource} read with #{response.code} and no #{resource}"
  end

  def raise_unless_done(response, request, consequence)
    return response if response.success?
    raise Refused.new("HubEE refused #{request} with #{response.code}: #{consequence}", code: response.code) if refusal?(response)

    raise Error, "HubEE did not answer #{request} (#{response.code}): #{consequence}"
  end

  def refusal?(response)
    response.code.between?(400, 499) && response.code != 429
  end

  def create_event(case_id:, current_status:, new_status:)
    url = "#{Settings.hubee.base_url}/teledossiers/v1/cases/#{case_id}/events"
    body = {
      "message" => "Dossier traité par le service.",
      "actionType" => "STATUS_UPDATE",
      "author" => "DINUM",
      "notification" => false,
      "caseCurrentStatus" => current_status,
      "caseNewStatus" => new_status,
    }

    post(url, body:)
  end

  def access_token
    @access_token ||= request_auth_token
  end

  def request_auth_token
    url = Settings.hubee.token_url
    client_id = Settings.hubee.client_id
    client_secret = Settings.hubee.client_secret
    authorization_token = Base64.strict_encode64("#{client_id}:#{client_secret}")

    body = {scope: "OSL", grant_type: "client_credentials"}.to_query

    response = post(url, body:) do |request|
      request["Content-Type"] = "application/x-www-form-urlencoded"
      request["Authorization"] = "Basic #{authorization_token}"
      request.body = body
    end

    raise Error, "HubEE token request failed with #{response.code}" unless response.success?

    response.body.dig("access_token")
  end

  def delete(url, &)
    uri = URI(url)

    request(net_class: Net::HTTP::Delete, uri: uri, &)
  end

  def get(url, query_params: {}, &)
    uri = URI(url)
    uri.query = URI.encode_www_form(query_params)

    request(net_class: Net::HTTP::Get, uri: uri, &)
  end

  def patch(url, body:, &)
    uri = URI(url)

    request(net_class: Net::HTTP::Patch, uri: uri, body: body, &)
  end

  def post(url, body:, encrypt_details: false, &)
    uri = URI(url)

    request(net_class: Net::HTTP::Post, uri: uri, body: body, encrypt_details:, &)
  end

  def put(url, body:, &)
    uri = URI(url)

    request(net_class: Net::HTTP::Put, uri: uri, body: body, &)
  end

  def request(net_class:, uri:, body: nil, encrypt_details: false)
    https = Net::HTTP.new(uri.host, uri.port)
    https.use_ssl = true
    https.open_timeout = 3
    https.read_timeout = 10
    https.write_timeout = 10
    https.max_retries = 0

    request = net_class.new(uri)

    if block_given?
      yield(request)
    else
      request["Content-Type"] = "application/json"
      request["Authorization"] = "Bearer #{access_token}"
      request.body = body.to_json if body
    end

    response = https.request(request)
    handle_error(request, response, encrypt_details:)

    Response.new(response)
  rescue Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse => e
    raise Error, "HubEE unreachable on #{net_class::METHOD} #{uri.path}: #{e.class}"
  end

  def handle_error(request, response, encrypt_details:)
    return if response.is_a?(Net::HTTPSuccess)

    path = request.uri.path
    method = request.method
    code = response.code.to_i
    extra = {request_id: response["X-Request-Id"]}
    extra[:encrypted_details] = EncryptedDetails.new(request:, response:).to_s if encrypt_details

    Sentry.capture_message("Hubee Error #{code} on #{method} #{path}", extra:)
  end
end
