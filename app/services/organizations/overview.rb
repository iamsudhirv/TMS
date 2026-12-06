module Organizations
  # Figures for the Organization page. Task/project/time figures come from the already policy-scoped relations,
  # so people only ever see numbers for work they are allowed to see.
  class Overview
    PROFILE_FIELDS = { logo: "Logo", description: "Description", industry: "Industry", contact_email: "Contact email",
                       contact_phone: "Phone number", website: "Website", address: "Address" }.freeze

    def self.call(...) = new(...).call

    def initialize(organization:, tasks:, projects:, entries:, include_usage: false, today: Date.current)
      @organization = organization
      @tasks = tasks
      @projects = projects
      @entries = entries
      @include_usage = include_usage
      @today = today
    end

    def call
      {
        members: members, roles: roles, admins: admins, newest: newest_members,
        projects: project_figures, tasks: task_figures,
        hours_30d: (@entries.finished.where(started_at: (@today - 30).in_time_zone..).sum(:minutes) / 60.0).round(1),
        usage: (@include_usage ? usage : nil),
        profile: profile_completeness, schedule: schedule
      }
    end

    private

    def members
      { active: Membership.active.count, inactive: Membership.inactive.count, pending: Invitation.pending.count }
    end

    def roles
      Membership.active.joins(:role).group("roles.name").count.sort_by { |name, count| [ -count, name ] }.map { |name, count| { label: name, value: count } }
    end

    def admins = Membership.active.joins(:role).where(roles: { key: "org_admin" }).includes({ user: :avatar_attachment }, :role).order(:created_at).limit(6).to_a

    def newest_members = Membership.active.includes({ user: :avatar_attachment }, :role).order(created_at: :desc, id: :desc).limit(5).to_a

    def project_figures
      by_status = @projects.group(:status).count
      { total: by_status.values.sum, open: @projects.open.count, by_status: Project::STATUSES.filter_map { |s| { label: s.humanize, value: by_status[s], key: s } if by_status[s].to_i.positive? } }
    end

    def task_figures
      { total: @tasks.count, open: @tasks.open.count, overdue: @tasks.overdue.count, done: @tasks.done.count,
        done_30d: @tasks.done.where(completed_at: (@today - 30).in_time_zone..).count }
    end

    # Attachments on this organization's tasks (what counts towards storage).
    def usage
      blobs = ActiveStorage::Blob.joins(:attachments).where(active_storage_attachments: { record_type: "Task", record_id: Task.select(:id) })
      { files: blobs.count, bytes: blobs.sum(:byte_size), exports: Export.count }
    end

    def profile_completeness
      done = PROFILE_FIELDS.keys.select { |field| field == :logo ? @organization.logo.attached? : @organization.public_send(field).present? }
      { percent: (done.size * 100.0 / PROFILE_FIELDS.size).round, missing: PROFILE_FIELDS.except(*done).values }
    end

    # Local time and whether the organization is inside its working days/hours right now.
    def schedule
      local = Time.current.in_time_zone(@organization.time_zone)
      minutes = local.hour * 60 + local.min
      start_m = @organization.working_hours_start.hour * 60 + @organization.working_hours_start.min
      end_m = @organization.working_hours_end.hour * 60 + @organization.working_hours_end.min
      { local_time: local, open_now: @organization.working_days.include?(local.wday) && minutes.between?(start_m, end_m) }
    end
  end
end
