namespace :tasku do
  desc "DEVELOPMENT ONLY: log realistic work-log time on the tickets already assigned to people, so the effort report has data. PROJECT=\"Anione\""
  task demo_effort: :environment do
    abort "Refusing to create demo data outside development." unless Rails.env.development?

    project = Tenant.unscoped { Project.where("name ILIKE ?", ENV.fetch("PROJECT")).first } or abort "Project not found"
    rng = Random.new(42)
    created = 0

    Tenant.with(project.organization) do
      qa_ids = project.project_memberships.where(project_role: "qa").pluck(:user_id)
      reporter_pool = project.project_memberships.pluck(:user_id)
      tasks = project.tasks.joins(:task_status).includes(:assignees, :task_status).where.not(id: TimeEntry.select(:task_id)).where.not(task_statuses: { category: "todo" })
      rows = []
      tasks.find_each do |task|
        assignees = task.assignees.to_a
        next if assignees.empty?

        estimate_minutes = (task.hours_required || 4).to_f * 60
        share = task.done? ? rng.rand(0.55..1.45) : rng.rand(0.15..0.7)
        finished_at = task.completed_at || Time.current
        assignees.each do |user|
          minutes = [ (estimate_minutes * share / assignees.size).round, 15 ].max.clamp(15, TimeEntry::MAX_MINUTES)
          started = [ finished_at - rng.rand(1..6).days, task.created_at ].max
          rows << { organization_id: project.organization_id, task_id: task.id, project_id: project.id, user_id: user.id, started_at: started, ended_at: started + minutes.minutes,
                    minutes: minutes, source: "manual", phase: "dev", note: "Demo work log", created_at: started, updated_at: started }
        end
        # Some finished tickets also went through QA, a few of them were sent back once.
        next unless task.done? && qa_ids.any? && rng.rand < 0.5

        qa_id = qa_ids[task.id % qa_ids.size]
        qa_minutes = [ (estimate_minutes * rng.rand(0.2..0.5)).round, 15 ].max
        rows << { organization_id: project.organization_id, task_id: task.id, project_id: project.id, user_id: qa_id, started_at: finished_at - 1.day, ended_at: finished_at - 1.day + qa_minutes.minutes,
                  minutes: qa_minutes, source: "manual", phase: "qa", note: "Demo QA pass", created_at: finished_at, updated_at: finished_at }
        task.update_columns(qa_assignee_id: qa_id, qa_result: "approved", qa_completed_at: finished_at)
        next unless rng.rand < 0.18

        ActivityLog.create!(organization_id: project.organization_id, trackable: task, action: "qa_sent_back", user_id: qa_id, created_at: finished_at - 2.days)
      end
      rows.each_slice(500) { |slice| TimeEntry.insert_all(slice); created += slice.size }
    end
    puts "Logged #{created} demo time entries on #{project.name}."
  end
end
