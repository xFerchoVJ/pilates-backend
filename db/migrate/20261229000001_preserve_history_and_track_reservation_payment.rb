# Solo agrega columnas: el código anterior sigue funcionando con este esquema y la
# migración se puede revertir. No modifica ni llena datos existentes.
class PreserveHistoryAndTrackReservationPayment < ActiveRecord::Migration[7.2]
  def change
    change_table :reservations do |t|
      # Con qué se pagó: package, credit, payment o manual. Queda nulo en reservas anteriores.
      t.string :paid_with
      t.references :user_class_package, foreign_key: true
      t.datetime :cancelled_at
      t.references :cancelled_by, foreign_key: { to_table: :users }
    end

    add_column :class_packages, :archived_at, :datetime
    add_column :lounges, :archived_at, :datetime
    add_column :lounge_designs, :archived_at, :datetime
    add_column :users, :deleted_at, :datetime
  end
end
