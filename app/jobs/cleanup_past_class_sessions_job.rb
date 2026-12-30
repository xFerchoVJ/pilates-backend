# Cierra las clases que se quedaron vacías y guarda las asistencias de las que terminaron.
# No borra nada: clases y reservas son historial.
class CleanupPastClassSessionsJob
  include Sidekiq::Job

  # Margen para ponerse al día si el job estuvo detenido.
  ATTENDANCE_LOOKBACK = 30.days

  def perform
    closed_count = close_empty_sessions
    recorded_count = record_attendances
    Rails.logger.info "Cleanup Job Done. Closed: #{closed_count}, Attendances recorded: #{recorded_count}"
  end

  private

  # Las que se vacían a última hora se cierran al cancelar (Reservation#cancel!). Aquí caen
  # las que nunca tuvieron reservas y cualquiera que se haya escapado.
  def close_empty_sessions
    empty_sessions = ClassSession.closable_when_empty.where.missing(:active_reservations)
    count_processed(empty_sessions, "closing") { |session| session.close_if_empty! ? 1 : 0 }
  end

  # Es idempotente: si una corrida falla, la siguiente completa lo que falte.
  def record_attendances
    finished_sessions = ClassSession.active.past
                                    .where(end_time: ATTENDANCE_LOOKBACK.ago..)
                                    .where(id: Reservation.active.select(:class_session_id))

    count_processed(finished_sessions, "recording attendances for") { |session| ClassAttendance.record_for!(session) }
  end

  def count_processed(sessions, action)
    total = 0
    sessions.find_each do |session|
      total += yield(session)
    rescue StandardError => e
      Rails.logger.error "Error #{action} session #{session.id}: #{e.message}"
    end
    total
  end
end
