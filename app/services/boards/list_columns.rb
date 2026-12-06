module Boards
  # The extra columns the board's list view can show next to the always-visible Task and Status columns.
  module ListColumns
    ALL = {
      "priority" => "Priority", "type" => "Type", "assignees" => "Assignees", "reporter" => "Reporter", "epic" => "Epic", "sprint" => "Sprint",
      "labels" => "Labels", "start" => "Start date", "due" => "Due date", "hours" => "Hours required", "logged" => "Hours logged",
      "qa" => "QA", "pull_requests" => "Pull requests", "subtasks" => "Subtasks", "updated" => "Last updated"
    }.freeze
    DEFAULT = %w[priority assignees due hours].freeze
    PREFERENCE = "board_columns".freeze

    # An explicit pick (even an empty one) wins, then what the person chose last time, then the defaults. Order follows ALL.
    def self.resolve(params, user)
      picked = params.key?(:cols) ? Array(params[:cols]) : user.preference(PREFERENCE, DEFAULT)
      ALL.keys & picked.map(&:to_s)
    end

    def self.label(key, epic_label: "Epic") = key == "epic" ? epic_label : ALL.fetch(key)
  end
end
