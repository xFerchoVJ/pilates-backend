# Por qué y quién cerró una clase. Queda nulo en las que se cerraron antes.
class AddClosureDetailsToClassSessions < ActiveRecord::Migration[7.2]
  def change
    change_table :class_sessions do |t|
      t.string :closed_reason
      t.references :closed_by, foreign_key: { to_table: :users }
    end
  end
end
