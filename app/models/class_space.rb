class ClassSpace < ApplicationRecord
  belongs_to :class_session
  # Un lugar puede tener reservas canceladas y a lo más una activa.
  has_many :reservations, dependent: :restrict_with_exception
  enum status: { available: 0, reserved: 1 }

  validates :label, presence: true
end
