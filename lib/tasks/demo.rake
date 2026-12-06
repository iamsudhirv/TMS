namespace :tasku do
  desc "DEVELOPMENT ONLY: add a demo team and many tasks to a project. PROJECT=\"Anione\" TASKS=2000 DEVS=25 PMS=5 QAS=12"
  task demo_workload: :environment do
    abort "Refusing to create demo data outside development." unless Rails.env.development?

    project = Tenant.unscoped { Project.where("name ILIKE ?", ENV.fetch("PROJECT")).first } or abort "Project not found"
    counts = { "team_member" => ENV.fetch("DEVS", 25).to_i, "project_manager" => ENV.fetch("PMS", 5).to_i, "qa" => ENV.fetch("QAS", 12).to_i }
    total_tasks = ENV.fetch("TASKS", 2000).to_i
    password = "password1234"

    first_names = %w[Aarav Vivaan Aditya Arjun Sai Reyansh Krishna Ishaan Rohan Kabir Ananya Diya Saanvi Aadhya Myra Kiara Riya Anika Navya Pari
                     Rahul Karan Nikhil Siddharth Varun Neha Pooja Isha Meera Tanvi Amit Vikram Manish Deepak Suresh Priya Sneha Kavya Divya Anjali]
    last_names = %w[Sharma Verma Gupta Singh Patel Mehta Shah Joshi Desai Iyer Nair Reddy Rao Kulkarni Chopra Malhotra Bansal Agarwal Jain Kapoor
                    Bhatt Trivedi Pandey Mishra Yadav Chauhan Thakur Saxena Menon Pillai]
    title_verbs = %w[Implement Fix Refactor Design Review Test Document Optimize Migrate Integrate Investigate Add Update Remove Automate Configure Validate Polish Audit Monitor]
    title_objects = [ "login flow", "payroll export", "salary breakup report", "invoice PDF", "dashboard widgets", "notification emails", "search filters",
                     "user permissions", "audit log", "REST API pagination", "mobile layout", "dark mode", "CSV import", "onboarding wizard", "file uploads",
                     "database indexes", "caching layer", "background jobs", "role management", "email templates", "reports module", "calendar sync",
                     "payment gateway", "session timeout", "rate limiting", "customer portal", "ticket workflow", "analytics charts", "settings page", "data backup" ]
    suffixes = [ "", "", "", " for Gujarat Floro Chemical", " (phase 2)", " – edge cases", " on staging", " before release", " for v2", " – client feedback" ]
    category_names = %w[Development Design Testing Documentation DevOps Support]
    label_names = %w[frontend backend api ux database security performance client-request tech-debt release]

    org = project.organization
    created_users = Hash.new { |h, k| h[k] = [] }

    Tenant.with(org) do
      TaskStatus.ensure_defaults!
      statuses = TaskStatus.ordered.index_by(&:name)
      status_weights = { "To Do" => 28, "In Progress" => 24, "In Review" => 10, "Blocked" => 4, "Done" => 34 }
      pick_status = lambda do
        roll = rand(100)
        acc = 0
        name = status_weights.find { |_, w| (acc += w) > roll }&.first || "To Do"
        statuses.fetch(name)
      end

      counts.each do |role_key, n|
        prefix = { "team_member" => "dev", "project_manager" => "pm", "qa" => "qa" }.fetch(role_key)
        role = Role.system(role_key)
        project_role = { "team_member" => "member", "project_manager" => "lead", "qa" => "qa" }.fetch(role_key)
        n.times do |i|
          first = first_names[(i * 7 + role_key.length) % first_names.size]
          last = last_names[(i * 11 + prefix.ord) % last_names.size]
          email = "#{prefix}#{format('%02d', i + 1)}@anione.test"
          user = User.find_by(email: email) || User.create!(email: email, first_name: first, last_name: last, username: "#{prefix}#{format('%02d', i + 1)}",
                                                            designation: role.name, password: password, password_confirmation: password)
          Membership.find_or_create_by!(organization: org, user: user) { |m| m.role = role; m.joined_at = Time.current }
          ProjectMembership.find_or_create_by!(project: project, user: user) { |pm| pm.project_role = project_role }
          created_users[role_key] << user
        end
      end

      categories = category_names.map { |n| TaskCategory.find_or_create_by!(name: n) { |c| c.color = TaskStatus::COLORS.sample } }
      labels = label_names.map { |n| Label.find_or_create_by!(name: n) { |l| l.color = TaskStatus::COLORS.sample } }
      devs = created_users["team_member"]
      pms = created_users["project_manager"]
      qas = created_users["qa"]
      owner = project.project_manager
      reporters = pms + [ owner ]
      now = Time.current
      assignee_rows = []
      label_rows = []

      total_tasks.times.each_slice(100) do |slice|
        Task.transaction do
          slice.each do
            verb = title_verbs.sample
            title = "#{verb} #{title_objects.sample}#{suffixes.sample}"
            testing = verb.in?(%w[Test Validate Audit]) || rand < 0.12
            type = if testing || verb == "Fix" then (rand < 0.6 ? "bug" : "task") else %w[task feature improvement task].sample end
            status = pick_status.call
            created = now - rand(0..60).days - rand(0..23).hours
            due = (created.to_date + rand(5..45))
            start = [ created.to_date, due - rand(1..14) ].max
            completed = status.done? ? [ created + rand(1..20).days, now ].min : nil
            task = Task.create!(
              project: project, reporter: reporters.sample, title: title, task_type: type, priority: %w[critical high high medium medium medium low].sample,
              task_status: status, task_category: categories.sample, start_date: start, due_date: due, hours_required: [ 1, 2, 3, 4, 6, 8, 12, 16, 24 ].sample,
              description: "#{title}.\n\nAcceptance criteria:\n- Works for all roles\n- Covered by tests\n- Documented in the changelog",
              created_at: created, updated_at: created, completed_at: completed
            )
            people = testing ? ([ qas.sample ] + (rand < 0.4 ? [ devs.sample ] : [])) : ([ devs.sample ] + (rand < 0.3 ? [ devs.sample ] : []) + (rand < 0.1 ? [ qas.sample ] : []))
            people.uniq.each { |u| assignee_rows << { organization_id: org.id, task_id: task.id, user_id: u.id, created_at: now, updated_at: now } }
            labels.sample(rand(0..2)).each { |l| label_rows << { organization_id: org.id, task_id: task.id, label_id: l.id, created_at: now, updated_at: now } }
          end
        end
        print "."
      end
      puts
      # Bulk insert skips callbacks on purpose: no notification/email flood for demo data.
      TaskAssignee.insert_all(assignee_rows) if assignee_rows.any?
      TaskLabel.insert_all(label_rows) if label_rows.any?
      Projects::Progress.call(project.reload)
    end

    Tenant.with(org) do
      puts "Project #{project.name}: #{Task.where(project_id: project.id).count} tasks, #{TaskAssignee.where(task_id: Task.where(project_id: project.id).select(:id)).count} assignments"
      puts Task.where(project_id: project.id).joins(:task_status).group("task_statuses.name").count.inspect
      puts "Team: #{counts.map { |k, v| "#{v} #{k}" }.join(', ')} — login with e.g. dev01@anione.test / #{password}"
    end
  end
end
