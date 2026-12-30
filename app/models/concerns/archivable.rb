# Para registros que ya tienen historial ligado (ventas, clases): en lugar de borrarse
# se archivan y dejan de mostrarse.
module Archivable
  extend ActiveSupport::Concern

  included do
    scope :not_archived, -> { where(archived_at: nil) }
  end

  def archive!
    update_columns(archived_at: Time.current, updated_at: Time.current) if archived_at.nil?
  end
end
