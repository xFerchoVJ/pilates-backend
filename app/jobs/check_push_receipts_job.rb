# Consulta en Expo si los avisos llegaron a Apple y Google, y da de baja los teléfonos
# donde ya no está instalada la app.
class CheckPushReceiptsJob
  include Sidekiq::Job

  def perform
    NotificationDelivery.awaiting_receipts.find_in_batches(batch_size: 100) { |deliveries| check(deliveries) }
  rescue Notifications::ExpoClient::Error => e
    Rails.logger.error "Error checking push receipts: #{e.message}"
  end

  private

  def check(deliveries)
    ids = deliveries.flat_map { |delivery| delivery.tickets.pluck("id") }
    receipts = ids.each_slice(300).map { |slice| Notifications::ExpoClient.new.receipts(slice) }.reduce({}, :merge)
    deliveries.each { |delivery| record(delivery, receipts) }
  end

  def record(delivery, receipts)
    results = delivery.tickets.map { |ticket| [ ticket["device_id"], receipts[ticket["id"]] ] }
    # Si falta alguno, se vuelve a consultar en la siguiente corrida.
    return if results.any? { |_, receipt| receipt.nil? }

    failed = results.reject { |_, receipt| receipt["status"] == "ok" }
    errors = failed.map { |_, receipt| receipt.dig("details", "error") || receipt["message"] }
    unlink(delivery, failed.map(&:first).zip(errors))
    Rails.logger.error "Push #{delivery.event_key} not delivered: #{errors.uniq.join(', ')}" if errors.any?

    delivery.receipts_checked_at = Time.current
    delivery.error = errors.uniq.join(", ") if errors.any?
    delivery.status = "failed" if failed.size == results.size
    delivery.save!
  end

  # Un teléfono que se registró de nuevo después del envío sigue activo.
  def unlink(delivery, failures)
    gone = failures.filter_map { |device_id, error| device_id if error == "DeviceNotRegistered" }
    Device.where(id: gone, updated_at: ..delivery.sent_at).destroy_all
  end
end
