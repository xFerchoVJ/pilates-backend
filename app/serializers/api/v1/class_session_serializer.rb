class Api::V1::ClassSessionSerializer < ActiveModel::Serializer
  attributes :id, :name, :description, :start_time, :end_time, :spots_left, :users_for_class, :users_count_for_class, :price,
             :closed, :closed_at, :closed_reason
  has_one :instructor, serializer: Api::V1::UsersSerializer
  belongs_to :lounge, serializer: Api::V1::LoungesSerializer
  has_many :class_spaces

  def start_time
    object.start_time&.in_time_zone("America/Mexico_City")&.iso8601
  end

  def end_time
    object.end_time&.in_time_zone("America/Mexico_City")&.iso8601
  end

  def closed
    object.closed?
  end

  def closed_at
    object.deleted_at
  end

  def spots_left
    object.spots_left
  end

  # Instructoras y administradoras ven a todas. Una alumna solo se ve a sí misma: el resto
  # son datos personales y de salud. El total va en users_count_for_class.
  def users_for_class
    visible_reservations.map do |reservation|
      {
        id: reservation.user.id,
        name: reservation.user.name,
        last_name: reservation.user.last_name,
        email: reservation.user.email,
        phone: reservation.user.phone,
        class_space_id: reservation.class_space.id,
        class_space_label: reservation.class_space.label,
        class_space_x: reservation.class_space.x,
        class_space_y: reservation.class_space.y,
        status: reservation.status,
        injuries: reservation.user.injuries
      }
    end
  end

  def users_count_for_class
    object.active_reservations.size
  end

  private

  def visible_reservations
    reservations = object.active_reservations
    return reservations if scope&.admin? || scope&.instructor?

    reservations.select { |reservation| scope && reservation.user_id == scope.id }
  end
end
