# Habla con el servicio de avisos de Expo. Distingue lo que se puede reintentar de lo que
# no, para que un reintento nunca repita un aviso que ya salió.
class Notifications::ExpoClient
  class Error < StandardError; end
  # Expo no recibió la petición o pidió repetirla (429, 5xx).
  class NotSentError < Error; end

  URL = "https://exp.host/--/api/v2/push"
  HEADERS = { "Content-Type" => "application/json", "Accept" => "application/json" }.freeze
  NEVER_CONNECTED = %i[couldnt_resolve_host couldnt_connect ssl_connect_error].freeze

  # Regresa un comprobante por mensaje, en el mismo orden.
  def send_messages(messages)
    post("send", messages)
  end

  # Regresa { id => recibo }. Los que aún no están listos no vienen.
  def receipts(ids)
    post("getReceipts", { ids: ids })
  end

  private

  def post(path, payload)
    response = Typhoeus.post("#{URL}/#{path}", body: payload.to_json, headers: HEADERS, connecttimeout: 5, timeout: 15)
    raise NotSentError, "Expo no respondió: #{response.return_code} #{response.code}" if not_sent?(response)
    raise Error, "Expo rechazó el envío: #{response.return_code} #{response.code}" unless response.success?

    JSON.parse(response.body).fetch("data")
  rescue JSON::ParserError, KeyError
    raise Error, "Expo contestó algo inesperado"
  end

  def not_sent?(response)
    response.return_code.in?(NEVER_CONNECTED) ||
      (response.timed_out? && response.connect_time.to_f.zero?) ||
      response.code == 429 || response.code.to_i >= 500
  end
end
