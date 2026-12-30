class ClassSession < ApplicationRecord
  # Lo que necesita ClassSessionSerializer para listar sin consultas por cada clase.
  LISTING_PRELOADS = [
    :lounge, :class_spaces,
    { instructor: User::LISTING_PRELOADS, active_reservations: [ :class_space, { user: :injuries } ] }
  ].freeze

  # Una clase sin reservas activas se cierra cuando falta este tiempo o menos.
  CLOSE_EMPTY_BEFORE = 1.hour
  # empty: se quedó sin reservas. studio: la eliminó una administradora o su instructora.
  CLOSED_REASONS = %w[empty studio].freeze

  belongs_to :instructor, class_name: "User"
  belongs_to :closed_by, class_name: "User", optional: true
  # Una clase con reservas (activas o canceladas) es historial: se cierra con
  # soft_delete!, nunca se borra. Debe declararse antes que los demás dependents.
  has_many :reservations, dependent: :restrict_with_exception
  has_many :active_reservations, -> { active }, class_name: "Reservation", inverse_of: :class_session
  has_many :class_waitlist_notifications, dependent: :delete_all
  has_many :class_spaces, dependent: :destroy
  belongs_to :lounge
  belongs_to :class_session_template_publication, optional: true

  validates :name, :start_time, :end_time, :instructor_id, :lounge_id, :price, presence: true
  validates :price, numericality: { greater_than: 0 }
  validates :closed_reason, inclusion: { in: CLOSED_REASONS }, allow_nil: true

  validate :end_after_start
  validate :user_is_instructor

  after_create :create_class_spaces

  def spots_left
    return class_spaces.count(&:available?) if class_spaces.loaded?

    class_spaces.available.count
  end

  def full?
    spots_left <= 0
  end

  # Query scopes for filtering
  scope :search_text, ->(term) {
    t = "%#{term}%"
    where("name ILIKE ? OR description ILIKE ?", t, t)
  }
  scope :by_instructor, ->(instructor_id) { where(instructor_id: instructor_id) }
  scope :capacity_min, ->(min) { where("class_spaces.count >= ?", min.to_i) }
  scope :capacity_max, ->(max) { where("class_spaces.count <= ?", max.to_i) }
  scope :by_lounge, ->(lounge_id) { where(lounge_id: lounge_id) }
  scope :start_time_from, ->(time) { where("start_time >= ?", parse_time(time)) }
  scope :start_time_to, ->(time) { where("start_time <= ?", parse_time(time)) }
  scope :date_from, ->(date) {
    parsed_date = parse_date(date)
    return none unless parsed_date
    where("start_time >= ?", parsed_date.beginning_of_day)
  }
  scope :date_to, ->(date) {
    parsed_date = parse_date(date)
    return none unless parsed_date
    where("start_time <= ?", parsed_date.end_of_day)
  }
  scope :upcoming, -> { where("end_time >= ?", Time.current) }
  scope :past, -> { where("end_time < ?", Time.current) }
  # Lo que las respuestas incrustadas (sesión, salones) incluyen sin crecer con el historial.
  scope :recent_or_upcoming, -> { where(end_time: 8.days.ago..) }
  scope :price_min, ->(min) { where("price >= ?", min.to_i) }
  scope :price_max, ->(max) { where("price <= ?", max.to_i) }

  # Soft delete scopes
  scope :active, -> { where(deleted_at: nil) }
  scope :deleted, -> { where.not(deleted_at: nil) }
  # Customers see only active classes that haven't finished (assuming 'upcoming' covers future end_time)
  scope :visible_to_customers, -> { active.upcoming }
  scope :closable_when_empty, -> { active.upcoming.where(start_time: ..CLOSE_EMPTY_BEFORE.from_now) }

  # "a las 9:00 a.m.", para avisos.
  def clock_text
    "#{start_time.strftime('%-l') == '1' ? 'a la' : 'a las'} #{I18n.l(start_time, format: :clock, locale: :es)}"
  end

  def closed?
    deleted_at.present?
  end

  # Cierra la clase sin borrar nada. No valida lo demás: una clase cuya instructora cambió
  # de rol también se tiene que poder cerrar.
  def soft_delete!(reason: "studio", by: nil)
    return if closed?

    assign_attributes(deleted_at: Time.current, closed_reason: reason, closed_by: by)
    save!(validate: false)
  end

  # Bloquea la clase y vuelve a contar, por si alguien reserva en ese instante. Regresa si la cerró.
  def close_if_empty!
    with_lock do
      closable = !closed? && start_time <= CLOSE_EMPTY_BEFORE.from_now && end_time > Time.current
      next false if !closable || reservations.active.exists?

      soft_delete!(reason: "empty")
      Rails.logger.info "Closed session #{id} (#{name}) - no reservations, starts at #{start_time}"
      true
    end
  end

  private

  def end_after_start
    return if end_time.blank? || start_time.blank?
    errors.add(:end_time, "debe ser después de la hora de inicio") if end_time <= start_time
  end

  def user_is_instructor
    return if instructor_id.blank?
    user = User.find_by(id: instructor_id)
    errors.add(:instructor, "debe ser instructor") unless user&.instructor?
  end

  def self.parse_time(value)
    Time.parse(value)
  rescue ArgumentError, TypeError
    nil
  end

  def self.parse_date(value)
    return value if value.is_a?(Date) || value.is_a?(Time) || value.is_a?(DateTime)
    Date.parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  def create_class_spaces
    design = lounge.lounge_design
    return unless design&.layout_json&.dig("spaces")

    design.layout_json["spaces"].each do |space|
      class_spaces.create!(
        label: space["label"],
        x: space["x"],
        y: space["y"],
      )
    end
  end
end
