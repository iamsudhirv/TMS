module ApplicationHelper
  ICON_DIR = Rails.root.join("app/assets/icons")
  ICON_CACHE = Concurrent::Map.new

  # Inline Lucide icon (SVG files are vendored under app/assets/icons).
  # The signed-in person's chosen interface font (see UiFont).
  # Resized copy of an uploaded image when libvips is available; otherwise the original (CSS keeps it small), so images never break.
  def image_source(attachment, size)
    return url_for(attachment) unless vips_available?

    url_for(attachment.variant(resize_to_fill: [ size, size ]))
  end

  # What this organization calls an epic, e.g. "Module" / "Modules".
  def epic_label = current_organization&.epic_label || "Epic"
  def epics_label = current_organization&.epic_label_plural || "Epics"

  # "a" or "an" for a label ("an epic", "a module").
  def article_for(word) = word.to_s.match?(/\A[aeiou]/i) ? "an" : "a"

  def story_label = current_organization&.story_label || "Story"
  def stories_label = current_organization&.story_label_plural || "Stories"

  # Task type as people read it: "story" uses the organization's own word.
  def task_type_label(type) = type.to_s == "story" ? story_label : type.to_s.humanize
  def task_type_options = Task::TYPES.map { |type| [ task_type_label(type), type ] }

  def epic_tab_label(project) = safe_join([ epics_label, " ", content_tag(:span, number_with_delimiter(project.epics.count), class: "tab-count") ])

  def vips_available?
    return @@vips_available if defined?(@@vips_available)

    @@vips_available = begin
      require "vips"
      true
    rescue LoadError
      Rails.logger.warn("libvips not found - serving original images (install it: brew install vips / apt install libvips)")
      false
    end
  end

  def ui_font_size = UiFont.resolve_size(current_user&.preference("font_size"))
  def ui_font_weight = UiFont.resolve_weight(current_user&.preference("font_weight"))

  def ui_font_key = UiFont.resolve(current_user&.preference("font_family"))

  # Cache-buster for the generated custom-font CSS; nil when the organization has none (so no extra request).
  def custom_fonts_version = (@custom_fonts_version ||= CustomFont.version)

  def icon(name, size: 18, **options)
    name = name.to_s
    raise ArgumentError, "invalid icon name" unless name.match?(/\A[a-z0-9-]+\z/)

    svg = ICON_CACHE.fetch_or_store(name) { File.read(ICON_DIR.join("#{name}.svg")) }
    css = [ "icon", "icon-#{name}", options[:class] ].compact.join(" ")
    svg.sub(/width="\d+"/, %(width="#{size.to_i}")).sub(/height="\d+"/, %(height="#{size.to_i}"))
       .sub(/class="[^"]*"/, %(class="#{ERB::Util.h(css)}"))
       .sub("<svg", %(<svg aria-hidden="true")).html_safe
  end

  # What an inline-editable table cell shows for a task field (the same markup after an in-place save).
  def task_cell_display(task, field)
    case field.to_s
    when "hours_required" then format_hours(task.hours_required) || "—"
    when "start_date" then format_org_date(task.start_date).presence || "—"
    when "due_date" then format_org_date(task.due_date).presence || "—"
    when "priority" then priority_badge(task.priority)
    end
  end

  def avatar(user, size: nil)
    css = [ "avatar", ("avatar-#{size}" if size) ].compact.join(" ")
    if user.avatar.attached?
      image_tag image_source(user.avatar, 120), class: css, alt: user.full_name
    else
      tag.span(user.initials, class: css, title: user.full_name)
    end
  end

  def status_badge(status)
    kind = { "active" => "success", "accepted" => "success", "pending" => "warning", "inactive" => "muted",
             "revoked" => "muted", "expired" => "danger", "suspended" => "danger", "deleted" => "danger" }.fetch(status.to_s, "info")
    tag.span(status.to_s.humanize, class: "badge-soft badge-soft-#{kind}")
  end

  PROJECT_STATUS_KIND = { "planning" => "info", "active" => "success", "on_hold" => "warning", "completed" => "success",
                          "cancelled" => "muted", "archived" => "muted" }.freeze
  PRIORITY_KIND = { "critical" => "danger", "high" => "warning", "medium" => "info", "low" => "muted" }.freeze

  def project_status_badge(status)
    tag.span(status.to_s.humanize, class: "badge-soft badge-soft-#{PROJECT_STATUS_KIND.fetch(status.to_s, 'info')}")
  end

  def priority_badge(priority)
    tag.span(priority.to_s.humanize, class: "badge-soft badge-soft-#{PRIORITY_KIND.fetch(priority.to_s, 'info')}")
  end

  def task_status_badge(status) = tag.span(status.name, class: "chip chip-#{status.color}")

  def label_chip(label) = tag.span(label.name, class: "chip chip-#{label.color}")

  def task_type_icon(type)
    icon({ "bug" => "triangle-alert", "feature" => "star", "improvement" => "layers", "story" => "bookmark" }.fetch(type.to_s, "check"), size: 14)
  end

  # Markdown → safe HTML (see MarkdownRenderer): links become chips, @mentions are highlighted, raw HTML never renders.
  def rich_text(body) = tag.div(MarkdownRenderer.call(body), class: "markdown")

  def render_comment_body(body) = rich_text(body)

  # A user-supplied web address, or nil unless it is a plain http(s) URL (no credentials, no other schemes).
  def safe_external_url(value)
    uri = URI.parse(value.to_s.strip)
    uri.to_s if uri.is_a?(URI::HTTP) && uri.host.present? && uri.userinfo.nil?
  rescue URI::InvalidURIError
    nil
  end

  # 8h, 1.5h, 0.25h
  def format_hours(hours) = hours.nil? ? nil : "#{hours.to_f.round(2).to_s.delete_suffix('.0')}h"

  # "12 Nov" this year, "12 Nov 2027" otherwise (for compact cards).
  def short_date(date) = date&.strftime(date.year == Date.current.year ? "%d %b" : "%d %b %Y")

  # People worth one click away when commenting: assignees, watchers and the reporter first, then other project members.
  def mention_candidates(task, limit: 8)
    ids = (task.task_assignees.pluck(:user_id) + task.task_watchers.pluck(:user_id) + [ task.reporter_id ]).uniq
    ids += task.project.project_memberships.where.not(user_id: ids).limit(limit).pluck(:user_id)
    users = User.where(id: ids.first(limit)).includes(:avatar_attachment).index_by(&:id)
    ids.first(limit).filter_map { |id| users[id] }
  end

  ACTIVITY_VERBS = { "created" => "created", "updated" => "updated", "deleted" => "deleted", "commented" => "commented on", "comment_deleted" => "deleted a comment on",
                     "attachments_added" => "attached files to", "attachment_removed" => "removed a file from", "dependency_added" => "linked a dependency on",
                     "dependency_removed" => "removed a dependency from", "pull_request_added" => "linked a pull request to", "pull_request_removed" => "removed a pull request from",
                     "assignees_changed" => "changed the assignees of", "member_added" => "added a member to", "member_role_changed" => "changed a member's role in",
                     "member_removed" => "removed a member from", "assigned_to_qa" => "assigned to QA:", "qa_reassigned" => "changed the QA member of",
                     "qa_approved" => "approved in QA and handed to the reporter:", "verified_closed" => "verified and closed", "estimate_set" => "set an estimate on", "verification_reopened" => "reopened after verification:", "qa_sent_back" => "sent back to development:" }.freeze

  # "Ada Admin linked a pull request to ABC-12 Fix login" — with a link to the task/project when it still exists.
  def activity_summary(log)
    who = tag.strong(log.user&.full_name || "System")
    verb = ACTIVITY_VERBS.fetch(log.action, log.action.tr("_", " "))
    safe_join([ who, " ", verb, " ", activity_target(log) ])
  end

  def activity_target(log)
    record = log.trackable
    case record
    when Task then link_to("#{record.key} #{record.title.truncate(48)}", task_path(record), class: "activity-link")
    when Project then link_to(record.name, project_path(record), class: "activity-link")
    when nil
      name = log.previous_values["title"] || log.previous_values["name"] || log.new_values["title"] || log.new_values["name"]
      tag.span([ log.trackable_type.underscore.humanize.downcase, (name && "“#{name.to_s.truncate(40)}”") ].compact.join(" "), class: "text-muted")
    else tag.span(log.trackable_type.underscore.humanize.downcase, class: "text-muted")
    end
  end



  def progress_bar(percent)
    tag.div(class: "progress", role: "progressbar", "aria-valuenow": percent, "aria-valuemin": 0, "aria-valuemax": 100) do
      tag.div(class: "progress-bar pct-#{percent.to_i.clamp(0, 100)}") { "#{percent.to_i}%" }
    end
  end

  NAV_TONES = { "layout-dashboard" => "indigo", "folder-kanban" => "blue", "list-checks" => "emerald", "calendar-days" => "rose",
                "timer" => "amber", "bar-chart-3" => "violet", "users" => "sky", "shield-check" => "teal", "building-2" => "orange",
                "tag" => "pink", "settings" => "slate", "file-text" => "cyan", "download" => "teal", "type" => "violet" }.freeze

  # Sidebar link with a colour-coded icon tile.
  def nav_item(label, path, icon_name, active: nil, **options)
    active = current_page?(path) if active.nil?
    link_to path, class: [ "nav-link", ("active" if active) ], title: label, **options do
      safe_join([ tag.span(icon(icon_name, size: 17), class: "nav-icon tone-#{NAV_TONES.fetch(icon_name, 'indigo')}"), tag.span(label, class: "nav-text") ])
    end
  end

  def breadcrumbs(*crumbs)
    content_for(:breadcrumbs) do
      tag.nav("aria-label": "breadcrumb") do
        tag.ol(class: "breadcrumb") do
          items = crumbs.each_with_index.map do |(label, path), i|
            last = i == crumbs.size - 1
            tag.li(class: [ "breadcrumb-item", ("active" if last) ], "aria-current": ("page" if last)) do
              last || path.nil? ? label : link_to(label, path)
            end
          end
          safe_join(items)
        end
      end
    end
  end

  def page_header(title, subtitle: nil, &actions)
    tag.div(class: "page-header") do
      safe_join([
        tag.div { safe_join([ tag.h1(title), (tag.p(subtitle, class: "subtitle") if subtitle) ].compact) },
        (tag.div(capture(&actions), class: "page-actions") if actions)
      ].compact)
    end
  end

  def field_errors(record, attribute)
    messages = record.errors[attribute]
    tag.div(messages.to_sentence, class: "field-errors") if messages.any?
  end

  # Amount with the organization's currency symbol: ₹1,20,000 style grouping is not used; plain thousands separators.
  def format_money(amount)
    return "—" if amount.nil?

    number_to_currency(amount.to_f, unit: current_organization&.currency_symbol.to_s, precision: (amount.to_f % 1).zero? ? 0 : 2, format: "%u%n")
  end

  # 17:30 or 5:30 PM depending on the organization's setting.
  def format_org_time(value)
    return "—" if value.blank?

    value.in_time_zone.strftime(current_organization&.time_format_24h? == false ? "%-I:%M %p" : "%H:%M")
  end

  def format_org_date(value)
    return "—" if value.blank?

    value.in_time_zone.strftime(Current.organization&.date_format || "%d %b %Y")
  end

  def pagination_bar(pagy, anchor: nil)
    return if pagy.last <= 1 && pagy.count <= pagy.limit

    render "shared/pagination", pagy: pagy, anchor: anchor
  end
end
