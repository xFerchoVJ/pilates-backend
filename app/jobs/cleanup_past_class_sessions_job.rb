# Cierra las clases que se quedaron vacías y guarda las asistencias de las que terminaron.
# No borra nada: clases y reservas son historial.
class CleanupPastClassSessionsJob
  include Sidekiq::Job

  CLOSE_BEFORE = 1.hour
  # Margen para ponerse al día si el job estuvo detenido.
  ATTENDANCE_LOOKBACK = 30.days

  def perform
    closed_count = close_empty_sessions
    recorded_count = record_attendances
    Rails.logger.info "Cleanup Job Done. Closed: #{closed_count}, Attendances recorded: #{recorded_count}"
  end

  private

  def close_empty_sessions
    empty_sessions = ClassSession.active
                                 .where(start_time: Time.current..CLOSE_BEFORE.from_now)
                                 .where.missing(:active_reservations)

    count_processed(empty_sessions, "closing") { |session| close_if_still_empty(session) }
  end

  # Bloquea la clase y vuelve a contar, por si alguien reservó en ese instante.
  def close_if_still_empty(session)
    session.with_lock do
      next 0 if session.deleted_at.present? || session.reservations.active.exists?

      session.soft_delete!
      Rails.logger.info "Closed session #{session.id} (#{session.name}) - no reservations, starts at #{session.start_time}"
      1
    end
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
