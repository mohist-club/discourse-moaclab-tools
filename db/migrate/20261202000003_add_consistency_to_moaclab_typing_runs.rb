# frozen_string_literal: true

# Consistency is derived from the per-second key counts the Typing component
# sends with a run. Runs stored before 1.9.0 keep NULL. Raw speed needs no
# column: it is computed from keystrokes.
class AddConsistencyToMoaclabTypingRuns < ActiveRecord::Migration[7.1]
  def change
    add_column :moaclab_typing_runs, :consistency, :decimal, precision: 5, scale: 2
  end
end
