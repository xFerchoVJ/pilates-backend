class CreateClassAttendances < ActiveRecord::Migration[7.2]
  # Snapshot de asistencias: sobrevive al hard delete de class_sessions/reservations
  # que hace CleanupPastClassSessionsJob. Por eso class_session_id, instructor_id y
  # lounge_id NO tienen foreign key: apuntan a registros que se borran.
  def change
    create_table :class_attendances do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.bigint :class_session_id, null: false
      t.string :class_name, null: false
      t.datetime :start_time, null: false
      t.datetime :end_time, null: false
      t.bigint :instructor_id
      t.string :instructor_name
      t.bigint :lounge_id
      t.string :lounge_name
      t.string :space_label

      t.timestamps
    end

    add_index :class_attendances, [ :user_id, :class_session_id ],
              unique: true,
              name: "idx_class_attendances_user_session"
    add_index :class_attendances, [ :user_id, :start_time ]
    add_index :class_attendances, :start_time
  end
end
