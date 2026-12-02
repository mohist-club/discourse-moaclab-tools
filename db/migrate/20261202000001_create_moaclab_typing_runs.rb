# frozen_string_literal: true

# One row per finished Typing run of a logged-in user. Only counters are kept,
# never the text that was typed.
class CreateMoaclabTypingRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :moaclab_typing_runs do |t|
      t.integer :user_id, null: false
      t.integer :duration, null: false
      t.string :wordlist, null: false, limit: 16
      t.string :language, null: false, limit: 8
      t.boolean :hard, null: false, default: false
      t.integer :correct_chars, null: false
      t.integer :keystrokes, null: false
      t.integer :errors_count, null: false
      t.integer :best_streak, null: false, default: 0
      t.decimal :wpm, null: false, precision: 6, scale: 2
      t.decimal :accuracy, null: false, precision: 5, scale: 2
      t.boolean :ranked, null: false, default: false
      t.boolean :flagged, null: false, default: false
      t.datetime :created_at, null: false
    end

    add_index :moaclab_typing_runs, %i[user_id created_at]
    add_index :moaclab_typing_runs, %i[user_id duration wpm]
    add_foreign_key :moaclab_typing_runs, :users, on_delete: :cascade
  end
end
