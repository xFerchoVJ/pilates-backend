# Manda un aviso push a los teléfonos de una persona, una sola vez por evento
# (event_key). Lanza ExpoClient::NotSentError si no salió y conviene reintentar.
class Notifications::PushNotificationsService
  def initialize(user:, event_key:, title:, body:, data: {})
    @user = user
    @event_key = event_key
    @title = title
    @body = body
    @data = data
  end

  # Regresa si el aviso salió en esta llamada.
  def call
    devices = @user.devices.reachable.to_a
    return false if devices.empty?

    delivery = NotificationDelivery.claim(event_key: @event_key, user: @user, channel: "push")
    return false unless delivery

    deliver(delivery, devices)
  end

  private

  def deliver(delivery, devices)
    delivery.update!(title: @title, body: @body)
    tickets = Notifications::ExpoClient.new.send_messages(devices.map { |device| message_for(device) })
    record(delivery, devices.zip(tickets))
  rescue Notifications::ExpoClient::NotSentError => e
    delivery.retry_later!(e.message)
    raise
  rescue Notifications::ExpoClient::Error => e
    Rails.logger.error "Push #{@event_key} failed: #{e.message}"
    delivery.fail!(e.message)
    false
  end

  def message_for(device)
    {
      to: "ExponentPushToken[#{device.expo_push_token}]",
      title: @title,
      body: @body,
      data: @data,
      sound: "default",
      priority: "high"
    }
  end

  def record(delivery, results)
    accepted, rejected = results.partition { |_, ticket| ticket && ticket["status"] == "ok" }
    errors = rejected.map { |_, ticket| ticket&.dig("details", "error") || "Sin comprobante" }
    rejected.zip(errors) { |(device, _), error| device.destroy! if error == "DeviceNotRegistered" }

    delivery.update!(
      status: accepted.any? ? "sent" : "failed",
      sent_at: (Time.current if accepted.any?),
      tickets: accepted.map { |device, ticket| { id: ticket["id"], device_id: device.id } },
      error: errors.uniq.join(", ").presence
    )
    accepted.any?
  end
end
