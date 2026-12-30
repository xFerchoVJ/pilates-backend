# Recuerda a cada alumna su clase una hora antes. Corre cada 10 minutos y puede repetirse
# sin duplicar avisos: cada recordatorio se manda una vez por clase y horario.
class NotificateClassSessionJob
  include Sidekiq::Job

  # Amplio para que un retraso o una falla se recuperen en la siguiente corrida.
  STARTS_IN = (15.minutes..65.minutes)

  def perform
    due_reservations.ids.each { |id| remind(id) }
  end

  private

  # Quien reservó con menos de una hora ya sabe a qué hora es.
  def due_reservations
    Reservation.active.joins(:class_session)
               .merge(ClassSession.active.where(start_time: STARTS_IN.begin.from_now..STARTS_IN.end.from_now))
               .where("reservations.created_at <= class_sessions.start_time - INTERVAL '1 hour'")
  end

  # Relee la reserva y la clase justo antes de enviar.
  def remind(reservation_id)
    reservation = due_reservations.includes(:user, :class_session).find_by(id: reservation_id)
    return unless reservation

    class_session = reservation.class_session
    Notifications::PushNotificationsService.new(
      user: reservation.user,
      event_key: "class_reminder:#{class_session.id}:#{class_session.start_time.to_i}",
      title: "Recordatorio de clase",
      body: "Tu clase #{class_session.name} comienza #{class_session.clock_text}",
      data: { type: "class_reminder", class_session_id: class_session.id, start_time: class_session.start_time.iso8601 }
    ).call
  rescue StandardError => e
    # Una falla no debe dejar sin aviso a las demás; la siguiente corrida lo reintenta.
    Rails.logger.error "Error reminding reservation #{reservation_id}: #{e.message}"
  end
end
