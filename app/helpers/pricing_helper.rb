# Content of the public pricing page. The prices and limits are PLACEHOLDERS sitting in the same band as Linear, Jira,
# Asana, ClickUp and Monday.com (free tier, ~$8–10 entry, ~$14–18 mid, custom enterprise): edit them here, in one place.
# Nothing in the app bills or enforces these limits yet.
module PricingHelper
  # USD per member per month. `yearly` is the per-month price when billed yearly.
  PRICING_PLANS = [
    { key: "free", name: "Free", tagline: "For small teams trying Tasku out.", monthly: 0, yearly: 0, cta: "Get started",
      limits: [ "Up to 10 members", "3 projects", "1 GB file storage" ],
      features: [ "Projects, tasks and subtasks", "Kanban board and calendar", "Comments, @mentions and attachments", "Built-in roles", "In-app and email notifications" ] },
    { key: "pro", name: "Pro", tagline: "For growing teams that plan in sprints.", monthly: 10, yearly: 8, cta: "Get started", featured: true,
      lead: "Everything in Free, plus",
      limits: [ "Unlimited members", "Unlimited projects", "50 GB file storage" ],
      features: [ "Gantt timeline with dependencies", "Sprints, epics and stories", "Time tracking and weekly timesheets", "Reports and CSV exports", "Pull request links" ] },
    { key: "business", name: "Business", tagline: "For organizations that need control.", monthly: 18, yearly: 14, cta: "Get started",
      lead: "Everything in Pro, plus",
      limits: [ "Unlimited members", "Unlimited projects", "500 GB file storage" ],
      features: [ "Custom roles and permissions", "Audit log", "Effort and performance reports", "QA review workflow", "Custom fonts and workspace branding", "Priority email support" ] },
    { key: "enterprise", name: "Enterprise", tagline: "For large teams with security and compliance needs.", monthly: nil, yearly: nil, cta: "Contact sales",
      lead: "Everything in Business, plus",
      limits: [ "Unlimited everything", "Custom storage" ],
      features: [ "Self-hosted deployment support", "Dedicated onboarding and migration help", "Security review and custom terms", "Invoice and purchase-order billing", "SLA and priority support" ] }
  ].freeze

  # [group, [[feature, free, pro, business, enterprise], …]]. true = included, false = not included, string = shown as text.
  PRICING_COMPARISON = [
    [ "Limits", [ [ "Members", "Up to 10", "Unlimited", "Unlimited", "Unlimited" ], [ "Projects", "3", "Unlimited", "Unlimited", "Unlimited" ],
                  [ "File storage", "1 GB", "50 GB", "500 GB", "Custom" ] ] ],
    [ "Planning", [ [ "Projects, tasks and subtasks", true, true, true, true ], [ "Kanban board", true, true, true, true ], [ "Calendar", true, true, true, true ],
                    [ "Labels, categories and custom statuses", true, true, true, true ], [ "Task dependencies", false, true, true, true ],
                    [ "Gantt timeline", false, true, true, true ], [ "Sprints and burndown", false, true, true, true ], [ "Epics and stories", false, true, true, true ] ] ],
    [ "Collaboration", [ [ "Comments and @mentions", true, true, true, true ], [ "File attachments", true, true, true, true ], [ "Notifications (app and email)", true, true, true, true ],
                         [ "Pull request links", false, true, true, true ], [ "QA review workflow", false, false, true, true ] ] ],
    [ "Time and reports", [ [ "Time tracking and timesheets", false, true, true, true ], [ "Project reports and charts", false, true, true, true ], [ "CSV exports", false, true, true, true ],
                            [ "Effort and performance reports", false, false, true, true ] ] ],
    [ "Access and security", [ [ "Isolated organizations", true, true, true, true ], [ "Built-in roles", true, true, true, true ], [ "Private projects", true, true, true, true ],
                               [ "Custom roles and permissions", false, false, true, true ], [ "Audit log", false, false, true, true ], [ "Single sign-on (SSO)", false, false, false, "Planned" ] ] ],
    [ "Support", [ [ "Help centre", true, true, true, true ], [ "Email support", false, true, true, true ], [ "Priority support", false, false, true, true ],
                   [ "Onboarding and SLA", false, false, false, true ] ] ]
  ].freeze

  PRICING_FAQ = [
    [ "What counts as a member?", "Anyone who can sign in to your organization and is not deactivated. Deactivate someone from the Members page and they stop counting from the next billing period." ],
    [ "Do viewers cost the same?", "Yes today: every active member counts, whatever their role. Tell us if you need cheaper read-only seats." ],
    [ "What does “billed yearly” mean?", "You pay once a year at the lower per-member price. Monthly billing costs a little more per member but you can stop at any time." ],
    [ "Can I change plan later?", "Yes. Upgrading takes effect immediately; downgrading takes effect at the end of the period. Your data is never deleted when you change plan." ],
    [ "What happens when I hit a Free limit?", "Existing work stays visible and editable. To add another member or project you upgrade to Pro." ],
    [ "Is my data separate from other customers?", "Yes. Every organization is isolated: its projects, tasks, files and people are never visible to another organization." ],
    [ "Can we host Tasku ourselves?", "Enterprise includes help deploying Tasku on your own servers with Docker, including database, background workers and backups." ]
  ].freeze

  # Views cannot see this module's constants, so they read the content through these.
  def pricing_plans = PRICING_PLANS
  def pricing_comparison = PRICING_COMPARISON
  def pricing_faq = PRICING_FAQ

  def pricing_amount(plan, period)
    value = plan[period.to_sym]
    value.nil? ? "Custom" : number_to_currency(value, precision: 0)
  end

  def pricing_period_note(plan, period)
    return "Talk to us for a quote" if plan[:monthly].nil?
    return "Free for everyone" if plan[:monthly].zero?

    period.to_s == "yearly" ? "per member / month, billed yearly" : "per member / month, billed monthly"
  end

  # Biggest percentage saved by paying yearly, for the toggle badge.
  def pricing_max_saving
    PRICING_PLANS.filter_map { |p| ((p[:monthly] - p[:yearly]) * 100.0 / p[:monthly]).round if p[:monthly].to_i.positive? }.max
  end

  # Enterprise "Contact sales": a mailto when SALES_EMAIL is configured, otherwise the registration page.
  def pricing_cta_path(plan)
    return new_registration_path unless plan[:key] == "enterprise"

    email = ENV["SALES_EMAIL"].presence
    email ? "mailto:#{email}?subject=#{ERB::Util.url_encode('Tasku Enterprise')}" : new_registration_path
  end
end
