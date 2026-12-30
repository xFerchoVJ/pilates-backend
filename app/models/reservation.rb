class Reservation < ApplicationRecord
  PAID_WITH = %w[package credit payment manual].freeze

  belongs_to :user
  belongs_to :class_session
  belongs_to :class_space
  # Paquete del que salió la clase. Al cancelar, la clase regresa a este mismo paquete.
  belongs_to :user_class_package, optional: true
  belongs_to :cancelled_by, class_name: "User", optional: true
  has_many :class_credits, dependent: :nullify

  # Todas las altas (app, panel y webhook) pasan por aquí: con la alumna y la clase
  # bloqueadas, las validaciones de cupo y duplicados ven datos definitivos.
  before_validation :lock_user_and_class_session, on: :create

  validates :user_id,
            uniqueness: { scope: :class_session_id, conditions: -> { active }, message: "ya tiene una reserva para esta clase" },
            if: :status?
  validates :user_id, :class_session_id, :class_space_id, presence: true
  validates :paid_with, inclusion: { in: PAID_WITH }, allow_nil: true
  validate :class_space_belongs_to_class_session
  validate :class_space_available, if: :taking_space?
  validate :class_session_not_full, if: :taking_space?
  validate :class_space_must_exist

  before_create :reserve_class_space
  before_update :move_to_new_class_space, if: -> { status? && class_space_id_changed? }
  after_create :mark_is_new_to_user
  after_create_commit :send_confirmation_email
  after_update :mark_space_as_available, if: :just_cancelled?
  after_destroy :mark_space_as_available
  after_commit :notify_waitlist, on: %i[update destroy], if: -> { destroyed? || just_cancelled? }

  scope :by_user, ->(user_id) { where(user_id: user_id) }
  scope :by_class_session, ->(class_session_id) { where(class_session_id: class_session_id) }
  scope :active, -> { where(status: true) }
  scope :created_from, ->(date) { where(created_at: date.beginning_of_day..) }
  scope :created_to, ->(date) { where(created_at: ..date.end_of_day) }

  # La reserva cambia de estado, no se borra. Las reglas de devolución viven en
  # Reservations::CancelService.
  def cancel!(by: nil)
    update!(status: false, cancelled_at: Time.current, cancelled_by: by)
  end

  private

  # Siempre en este orden (alumna, clase), para que dos operaciones no se bloqueen entre sí.
  def lock_user_and_class_session
    user.lock! if user&.persisted?
    class_session.lock! if class_session&.persisted?
    class_space&.reload if class_space&.persisted?
  end

  def taking_space?
    status? && (new_record? || class_space_id_changed?)
  end

  def just_cancelled?
    saved_change_to_status? && !status?
  end

  def class_space_belongs_to_class_session
    return if class_space.nil? || class_session_id.nil?
    unless class_space.class_session_id == class_session_id
      errors.add(:class_space, "no pertenece a esta clase")
    end
  end

  def class_space_available
    return if class_space.nil?
    if class_space.reserved?
      errors.add(:class_space, "ya está ocupado")
    end
  end

  def class_session_not_full
    return if class_session.nil?
    errors.add(:class_session, "La clase está llena") if class_session.full?
  end

  def class_space_must_exist
    # Ensure provided class_space_id references an existing ClassSpace
    if class_space_id.present? && class_space.nil?
      errors.add(:class_space, "no existe")
    end
  end

  def reserve_class_space
    return if class_space.nil?
    class_space.update!(status: :reserved)
  end

  def move_to_new_class_space
    ClassSpace.find_by(id: class_space_id_was)&.update!(status: :available)
    class_space.update!(status: :reserved)
  end

  def send_confirmation_email
    UserMailer.reservation_confirmation(self).deliver_later
  end

  def mark_space_as_available
    return if class_space.nil?
    class_space.update!(status: :available)
  end

  # Corre después del commit para no mandar pushes si la transacción se revierte.
  def notify_waitlist
    return if class_session.nil? || class_session.start_time <= Time.current

    notifications = ClassWaitlistNotification
                      .where(class_session_id: class_session_id, notified_at: nil)
    notifications.find_each do |entry|
      tokens = entry.user.devices.pluck(:expo_push_token).compact
      next if tokens.empty?

      Notifications::PushNotificationsService.new(
        tokens: tokens,
        title: "¡Un lugar se liberó!",
        body: "Hay un lugar disponible en #{class_session.name}. ¡Reserva antes de que se acabe!"
      ).call

      entry.update!(notified_at: Time.current)
    rescue StandardError => e
      # La reserva ya se canceló: un fallo de Expo no debe devolverle error al
      # usuario ni impedir que se avise al resto de la lista.
      Rails.logger.error "Error notifying waitlist entry #{entry.id}: #{e.message}"
    end
  end

  def mark_is_new_to_user
    return if user.is_new == false
    user.update!(is_new: false)
  end
end
