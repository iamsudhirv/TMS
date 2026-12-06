module Tasks
  class TimeEntriesController < BaseController
    before_action :set_task, only: :create

    def create
      attrs = params.expect(time_entry: %i[work_date duration note phase])
      minutes = TimeEntries::ParseDuration.call(attrs[:duration])
      phase = attrs[:phase].in?(%w[qa verify]) ? attrs[:phase] : "dev"
      entry = @task.time_entries.new(user: current_user, note: attrs[:note].presence, source: "manual", minutes: minutes, phase: phase)
      authorize entry
      if phase == "qa" && !policy(@task).log_qa_time?
        return redirect_to task_path(@task, anchor: "time"), alert: "QA time can be logged once the ticket is assigned to QA, by the QA member or someone who can edit the ticket."
      end
      if phase == "verify" && !policy(@task).log_verify_time?
        return redirect_to task_path(@task, anchor: "time"), alert: "Verification time can be logged while the ticket waits for its reporter, by the reporter or someone who can edit the ticket."
      end
      date = (Date.iso8601(attrs[:work_date].to_s) rescue nil) || Time.zone.today
      entry.started_at = date.in_time_zone.change(hour: 9)
      entry.ended_at = entry.started_at + minutes.to_i.minutes if minutes
      if minutes.nil?
        redirect_to task_path(@task, anchor: "time"), alert: "Enter a duration such as 1h 30m, 90m or 1.5."
      elsif entry.save
        redirect_to task_path(@task, anchor: "time"), notice: "#{minutes} min logged."
      else
        redirect_to task_path(@task, anchor: "time"), alert: entry.errors.full_messages.to_sentence
      end
    end

    def destroy
      entry = TimeEntry.find(params[:id])
      set_task(entry.task_id)
      authorize entry
      entry.destroy!
      redirect_back_or_to task_path(@task, anchor: "time"), notice: "Time entry deleted."
    end
  end
end
