module GeoApi
  class Api
    COMMUNES_URL = "https://geo.api.gouv.fr/communes?fields=nom,code,codesPostaux,codeEpci".freeze

    def communes
      http_connection.get(COMMUNES_URL).body
    end

    private

    def http_connection
      @http_connection ||= Faraday.new do |conn|
        conn.request :retry, max: 5
        conn.response :json
        conn.response :raise_error
        conn.options.timeout = 30
      end
    end
  end
end
