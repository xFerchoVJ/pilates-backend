# Registro de cada aviso enviado, para que un evento llegue una sola vez a cada persona
# por cada canal.
class NotificationDelivery < ApplicationRecord
  CHANNELS = %w[push email].freeze
  # sending: apartado, se está mandando. Si el proceso muere aquí no se repite.
  # retrying: no salió; el siguiente intento lo puede tomar.
  # sent y failed: definitivos.
  enum :status, { sending: "sending", sent: "sent", retrying: "retrying", failed: "failed" }, validate: true

  belongs_to :user
  validates :channel, inclusion: { in: CHANNELS }

  # Expo recomienda esperar 15 minutos y borra los recibos a las 24 horas.
  scope :awaiting_receipts, -> {
    sent.where(receipts_checked_at: nil, sent_at: 24.hours.ago..15.minutes.ago).where.not(tickets: [])
  }

  # Regresa el envío apartado, o nil si ese evento ya se mandó o lo está mandando otro proceso.
  def self.claim(event_key:, user:, channel:)
    event = { event_key: event_key, user_id: user.id, channel: channel }
    created = insert_all([ event.merge(status: "sending") ], unique_by: :idx_notification_deliveries_once).any?
    taken = created || retrying.where(event).update_all(status: "sending", updated_at: Time.current) == 1
    find_by!(event) if taken
  end

  def retry_later!(error) = update!(status: "retrying", error: error.to_s)
  def fail!(error) = update!(status: "failed", error: error.to_s)
end
