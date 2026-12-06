# A link from a task to a pull/merge request hosted anywhere (GitHub, GitLab, Bitbucket, Azure DevOps, …).
class PullRequest < ApplicationRecord
  include Tenant::Scoped

  MAX_PER_TASK = 20
  PROVIDERS = { "github.com" => "github", "gitlab.com" => "gitlab", "bitbucket.org" => "bitbucket", "dev.azure.com" => "azure" }.freeze

  belongs_to :task
  belongs_to :added_by, class_name: "User"

  before_validation :normalize_url
  before_validation { self.provider = detect_provider }

  validates :url, presence: true, length: { maximum: 2048 }
  validates :title, length: { maximum: 200 }
  validates :url, uniqueness: { scope: :task_id, message: "is already linked to this task" }
  validate :url_is_a_web_address
  validate :task_has_room, on: :create

  scope :oldest_first, -> { order(:created_at, :id) }

  # "owner/repo#12" for GitHub, "repo!12" for GitLab, otherwise "host/path…".
  def label
    return title if title.present?

    path = URI.parse(url).path.to_s
    case provider
    when "github" then path[%r{\A/([^/]+/[^/]+)/pull/(\d+)}] ? "#{Regexp.last_match(1)}##{Regexp.last_match(2)}" : fallback_label
    when "gitlab" then path[%r{/([^/]+)/-/merge_requests/(\d+)}] ? "#{Regexp.last_match(1)}!#{Regexp.last_match(2)}" : fallback_label
    else fallback_label
    end
  rescue URI::InvalidURIError
    url.truncate(60)
  end

  private

  def uri = @uri ||= (URI.parse(url.to_s) rescue nil)

  def normalize_url
    @uri = nil
    self.url = url.to_s.strip
    self.title = title.to_s.strip.presence
  end

  def detect_provider
    host = uri&.host.to_s.downcase.delete_prefix("www.")
    PROVIDERS[host] || (host.end_with?(".visualstudio.com") ? "azure" : (host.start_with?("gitlab.") ? "gitlab" : "other"))
  end

  def fallback_label = "#{uri.host}#{uri.path}".delete_suffix("/").truncate(60)

  # Only plain http(s) links: no javascript:/data: URLs, no embedded credentials.
  def url_is_a_web_address
    return if url.blank?

    valid = uri.is_a?(URI::HTTP) && uri.host.present? && uri.userinfo.nil? && url.match?(/\Ahttps?:\/\//i) && !url.match?(/\s/)
    errors.add(:url, "must be a full web address starting with http:// or https://") unless valid
  end

  def task_has_room
    errors.add(:base, "A task can have at most #{MAX_PER_TASK} pull requests") if task && task.pull_requests.count >= MAX_PER_TASK
  end
end
