class Reservation < ApplicationRecord
  belongs_to :user
  belongs_to :class_session
  belongs_to :class_space
  has_many :class_credits, dependent: :nullify

  validates :user_id, uniqueness: { scope: :class_session_id, message: "ya tiene una reserva para esta clase" }
  validates :user_id, :class_session_id, :class_space_id, presence: true
  validate :class_space_belongs_to_class_session
  validate :class_space_available
  validate :class_session_not_full
  validate :class_space_must_exist

  before_create :reserve_class_space
  after_create :mark_is_new_to_user
  after_create_commit :send_confirmation_email
  after_destroy :mark_space_as_available
  after_destroy_commit :notify_waitlist

  scope :by_user, ->(user_id) { where(user_id: user_id) }
  scope :by_class_session, ->(class_session_id) { where(class_session_id: class_session_id) }
  scope :active, -> { where(status: true) }

  private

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

  def send_confirmation_email
    UserMailer.reservation_confirmation(self).deliver_later
  end

  # Cuando la clase completa se está eliminando, sus espacios también se borran:
  # no tiene sentido liberarlos ni avisar a la lista de espera.
  def destroyed_with_class_session?
    destroyed_by_association&.active_record == ClassSession
  end

  def mark_space_as_available
    return if destroyed_with_class_session?
    return if class_space.nil?
    class_space.update!(status: :available)
  end

  # Corre después del commit para no mandar pushes si la transacción se revierte.
  def notify_waitlist
    return if destroyed_with_class_session?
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
