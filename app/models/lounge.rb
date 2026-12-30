class Lounge < ApplicationRecord
  include Archivable

  belongs_to :lounge_design
  has_many :class_sessions, dependent: :restrict_with_exception
  has_many :recent_class_sessions, -> { recent_or_upcoming }, class_name: "ClassSession", inverse_of: :lounge

  validates :name, presence: true
  validates :description, presence: true

  scope :search_text, ->(term) {
    t = "%#{term}%"
    where("name ILIKE ? OR description ILIKE ?", t, t)
  }
  scope :by_lounge_design, ->(lounge_design_id) { where(lounge_design_id: lounge_design_id) }
  scope :created_from, ->(date) { where("created_at >= ?", date.beginning_of_day) }
  scope :created_to, ->(date) { where("created_at <= ?", date.end_of_day) }
end
