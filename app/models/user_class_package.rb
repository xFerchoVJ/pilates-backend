class UserClassPackage < ApplicationRecord
  class NoClassesLeftError < StandardError; end

  belongs_to :user
  belongs_to :class_package
  has_many :reservations, dependent: :restrict_with_exception

  validates :remaining_classes, numericality: { greater_than_or_equal_to: 0 }

  scope :active, -> { where(status: "active") }

  # Query scopes for filtering
  scope :by_user, ->(user_id) { where(user_id: user_id) }
  scope :by_class_package, ->(class_package_id) { where(class_package_id: class_package_id) }
  scope :by_status, ->(status) { where(status: status) }
  scope :remaining_classes_min, ->(min) { where("remaining_classes >= ?", min.to_i) }
  scope :remaining_classes_max, ->(max) { where("remaining_classes <= ?", max.to_i) }
  scope :purchased_from, ->(date) { where("purchased_at >= ?", date.beginning_of_day) }
  scope :purchased_to, ->(date) { where("purchased_at <= ?", date.end_of_day) }
  scope :created_from, ->(date) { where("created_at >= ?", date.beginning_of_day) }
  scope :created_to, ->(date) { where("created_at <= ?", date.end_of_day) }

  def consume_class!
    return if class_package.unlimited?

    with_lock do
      raise NoClassesLeftError, "El paquete #{id} ya no tiene clases" unless remaining_classes.positive?

      left = remaining_classes - 1
      update!(remaining_classes: left, status: left.zero? ? "completed" : status)
    end
  end

  # Un paquete terminado vuelve a estar activo. Uno vencido (inactive) recibe la clase,
  # pero no se reactiva.
  def return_class!
    return if class_package.unlimited?

    with_lock do
      update!(remaining_classes: remaining_classes + 1, status: status == "completed" ? "active" : status)
    end
    Rails.logger.warn "Clase devuelta al paquete vencido #{id}: requiere revisión" if status == "inactive"
  end
end
