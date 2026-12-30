# Datos de contacto y horario del estudio, en un solo registro. Mientras nadie los edite
# se usan los de StudioSetting::DEFAULTS.
class CreateStudioSettings < ActiveRecord::Migration[7.2]
  def change
    create_table :studio_settings do |t|
      # Siempre 0: el índice único impide un segundo registro.
      t.integer :singleton_key, null: false, default: 0, index: { unique: true }
      t.string :phone, null: false
      t.string :whatsapp
      t.string :email, null: false
      t.string :address, null: false
      t.string :city, null: false
      t.text :maps_embed_url
      t.string :instagram_url
      # [{ "day": 1, "opens": "07:00", "closes": "12:00" }], con 0 = domingo.
      t.jsonb :opening_hours, null: false, default: []
      t.references :updated_by, foreign_key: { to_table: :users }

      t.timestamps
    end
  end
end
