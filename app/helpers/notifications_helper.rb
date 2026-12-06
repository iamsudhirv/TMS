module NotificationsHelper
  # One readable sentence per notification, built from the stored payload so it never goes stale in the DB.
  def self.sentence(notification)
    d = notification.data
    who = d["actor_name"] || "Someone"
    key = d["task_key"]
    case notification.kind
    when "task_assigned" then "#{who} assigned you #{key}: #{d['task_title']}"
    when "comment_added" then "#{who} commented on #{key}: #{d['task_title']}"
    when "mentioned" then "#{who} mentioned you on #{key}: #{d['task_title']}"
    when "status_changed" then "#{who} moved #{key} to #{d['to']}"
    when "due_soon" then "#{key} is due #{d['due_date']}: #{d['task_title']}"
    when "export_ready" then "Your export is ready: #{d['title']}"
    when "upload_failed" then "Upload failed: #{d['filename']} — #{d['error']}"
    when "export_failed" then "Your export failed: #{d['title']}"
    when "overdue" then "#{key} is overdue (was due #{d['due_date']}): #{d['task_title']}"
    else "#{key} was updated"
    end
  end

  def notification_sentence(notification) = NotificationsHelper.sentence(notification)

  def notification_icon(kind)
    { "task_assigned" => "user-plus", "comment_added" => "message-square", "mentioned" => "message-square", "status_changed" => "git-branch",
      "due_soon" => "clock", "overdue" => "triangle-alert", "export_ready" => "download", "export_failed" => "triangle-alert", "upload_failed" => "triangle-alert" }.fetch(kind, "bell")
  end
end
