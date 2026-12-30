# Registro de avisos enviados. El índice único hace que un mismo evento llegue una sola
# vez a cada persona por cada canal, aunque el job corra dos veces o en dos procesos.
class CreateNotificationDeliveries < ActiveRecord::Migration[7.2]
  def change
    create_table :notification_deliveries do |t|
      t.references :user, null: false, foreign_key: true
      t.string :event_key, null: false
      t.string :channel, null: false
      t.string :status, null: false
      t.string :title
      t.text :body
      # Comprobantes de Expo: [{ "id": "...", "device_id": 1 }]
      t.jsonb :tickets, null: false, default: []
      t.text :error
      t.datetime :sent_at
      t.datetime :receipts_checked_at

      t.timestamps
    end

    add_index :notification_deliveries, [ :event_key, :user_id, :channel ], unique: true, name: "idx_notification_deliveries_once"
    add_index :notification_deliveries, :sent_at, where: "receipts_checked_at IS NULL", name: "idx_notification_deliveries_pending_receipts"
  end
end
