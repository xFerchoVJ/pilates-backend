# Registro histórico e inmutable de que un usuario asistió a una clase.
# Se genera a partir de las reservas de clases ya finalizadas, antes de que
# CleanupPastClassSessionsJob las elimine definitivamente.
class ClassAttendance < ApplicationRecord
  belongs_to :user

  validates :class_session_id, :class_name, :start_time, :end_time, presence: true

  scope :in_year, ->(year) {
    from = Time.zone.local(year.to_i)
    where(start_time: from...from.next_year)
  }

  # Guarda una asistencia por cada reserva activa de la clase. Es idempotente:
  # si ya existe el registro (user_id, class_session_id) no se duplica.
  def self.record_for!(class_session)
    reservations = class_session.reservations.active.includes(:class_space).to_a
    return 0 if reservations.empty?

    instructor = class_session.instructor
    lounge = class_session.lounge

    rows = reservations.map do |reservation|
      {
        user_id: reservation.user_id,
        class_session_id: class_session.id,
        class_name: class_session.name,
        start_time: class_session.start_time,
        end_time: class_session.end_time,
        instructor_id: class_session.instructor_id,
        instructor_name: [ instructor&.name, instructor&.last_name ].compact.join(" ").presence,
        lounge_id: class_session.lounge_id,
        lounge_name: lounge&.name,
        space_label: reservation.class_space&.label
      }
    end

    insert_all(rows, unique_by: :idx_class_attendances_user_session)
    rows.size
  end
end
