# A CSV export generated in the background by Sidekiq (ExportJob) for one person, with the permissions they had when asking.
class Export < ApplicationRecord
  include Tenant::Scoped

  KINDS = %w[tasks timesheet mis].freeze
  STATUSES = %w[queued processing ready failed].freeze
  RETENTION = 7.days
  MAX_ACTIVE_PER_USER = 5
  MAX_PER_HOUR = 20
  # Request parameters an export may carry (everything else is dropped, so nothing unexpected is stored).
  PARAM_KEYS = %w[project_id q state status priority type assignee label category week user_id].freeze

  belongs_to :user
  has_one_attached :file

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validate :not_too_many_at_once, on: :create

  after_update_commit :broadcast_row

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  scope :expired, -> { where(expires_at: ..Time.current) }

  def self.clean_params(raw)
    raw.to_h.stringify_keys.slice(*PARAM_KEYS).transform_values { |v| v.to_s.first(100) }.compact_blank
  end

  def ready? = status == "ready"
  def failed? = status == "failed"
  def active? = status.in?(%w[queued processing])

  def title
    case kind
    when "tasks" then "Tasks#{" · #{project_name}" if params['project_id'].present?}"
    when "timesheet" then "Timesheet · week of #{params['week'].presence || 'this week'}"
    else "MIS report"
    end
  end

  def project_name = Project.find_by(id: params["project_id"])&.name

  private

  def not_too_many_at_once
    return unless user_id

    scope = Export.where(user_id: user_id)
    errors.add(:base, "You already have #{MAX_ACTIVE_PER_USER} exports in progress. Wait for one to finish.") if scope.where(status: %w[queued processing]).count >= MAX_ACTIVE_PER_USER
    errors.add(:base, "Too many exports in the last hour. Please try again later.") if scope.where(created_at: 1.hour.ago..).count >= MAX_PER_HOUR
  end

  # Live-updates the row on the Exports page while the job runs. A cable hiccup must never break the job.
  def broadcast_row
    Turbo::StreamsChannel.broadcast_replace_to(user, :exports, target: ActionView::RecordIdentifier.dom_id(self), partial: "exports/export", locals: { export: self })
  rescue StandardError => e
    Rails.logger.warn("export broadcast failed: #{e.class}: #{e.message}")
  end
end
