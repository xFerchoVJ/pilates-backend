class Device < ApplicationRecord
  belongs_to :user
  validates :expo_push_token, presence: true, uniqueness: true

  before_validation { self.expo_push_token = self.class.bare_token(expo_push_token) }

  # Los que se guardaron con el formato anterior nunca reciben avisos hasta normalizarse
  # (rails devices:normalize_tokens) o hasta que la app se vuelva a registrar.
  scope :reachable, -> { where.not("expo_push_token LIKE '%[%'") }

  # La app ha mandado el token como "abc" y como "ExponentPushToken[abc]". Se guarda "abc".
  def self.bare_token(token)
    token.to_s[/\[(.+)\]/, 1] || token.to_s.strip
  end

  # Un teléfono recibe avisos de una sola cuenta: la última que lo registró.
  def self.register!(user:, token:)
    bare = bare_token(token)
    transaction do
      device, *duplicates = where(expo_push_token: [ bare, "ExponentPushToken[#{bare}]" ]).order(updated_at: :desc).lock.to_a
      duplicates.each(&:destroy!)
      device ||= new
      device.update!(user: user, expo_push_token: bare, updated_at: Time.current)
      device
    end
  end
end
