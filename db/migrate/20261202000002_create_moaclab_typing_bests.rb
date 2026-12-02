# frozen_string_literal: true

# The leaderboard: each user's best ranked run per duration.
class CreateMoaclabTypingBests < ActiveRecord::Migration[7.1]
  def change
    create_table :moaclab_typing_bests do |t|
      t.integer :user_id, null: false
      t.integer :duration, null: false
      t.decimal :wpm, null: false, precision: 6, scale: 2
      t.decimal :accuracy, null: false, precision: 5, scale: 2
      t.bigint :run_id, null: false
      t.datetime :achieved_at, null: false
    end

    add_index :moaclab_typing_bests, %i[user_id duration], unique: true
    add_index :moaclab_typing_bests, %i[duration wpm achieved_at], order: { wpm: :desc }
    add_foreign_key :moaclab_typing_bests, :users, on_delete: :cascade
    add_foreign_key :moaclab_typing_bests, :moaclab_typing_runs, column: :run_id, on_delete: :cascade
  end
end
