class AddReporterVerification < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :time_entries, name: "time_entries_phase_valid"
    add_check_constraint :time_entries, "phase IN ('dev', 'qa', 'verify')", name: "time_entries_phase_valid"

    add_column :tasks, :verification_requested_at, :datetime
    add_column :tasks, :verified_at, :datetime
  end
end
