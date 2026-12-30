# Expo simulado: guarda los avisos que recibe y contesta con el formato real. Ninguna
# prueba sale a internet.
class FakeExpo
  attr_reader :messages, :receipt_requests, :receipt_errors

  def initialize
    @messages = []
    @receipt_requests = []
    @dead_tokens = []
    @failures = []
    @receipt_errors = {}
  end

  # El teléfono desinstaló la app: el aviso se rechaza al enviarlo.
  def reject_token(token) = @dead_tokens << token

  # Falla la siguiente petición. Ej.: code: 503, o return_code: :couldnt_connect
  def fail_next(**response) = @failures << response

  def bodies = messages.pluck("body")
  def tokens = messages.pluck("to")

  def post(url, body:, **)
    return Typhoeus::Response.new(**@failures.shift) if @failures.any?

    payload = JSON.parse(body)
    data = url.end_with?("getReceipts") ? receipts(payload["ids"]) : payload.map { |message| ticket(message) }
    Typhoeus::Response.new(code: 200, return_code: :ok, body: { data: data }.to_json)
  end

  private

  def ticket(message)
    return error("DeviceNotRegistered") if @dead_tokens.any? { |token| message["to"].include?(token) }

    messages << message
    { status: "ok", id: "ticket-#{messages.size}" }
  end

  def receipts(ids)
    receipt_requests << ids
    ids.index_with { |id| receipt_errors[id] ? error(receipt_errors[id]) : { status: "ok" } }
  end

  def error(code)
    { status: "error", message: "\"ExponentPushToken[x]\": #{code}", details: { error: code } }
  end
end

module ExpoHelpers
  def expo = @expo ||= FakeExpo.new
end

RSpec.configure do |config|
  config.include ExpoHelpers
  config.before { allow(Typhoeus).to receive(:post) { |url, **options| expo.post(url, **options) } }
end
