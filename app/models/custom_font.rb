# A Google Font an organization admin added (Fonts page). It joins the built-in UiFont choices for that organization only.
class CustomFont < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  # Letters, digits and spaces only: safe to place in a URL and in generated CSS.
  NAME_FORMAT = /\A[A-Za-z0-9][A-Za-z0-9 ]{1,59}\z/
  MAX_PER_ORGANIZATION = 25

  belongs_to :created_by, class_name: "User", optional: true

  before_validation :normalize_name, :assign_key

  validates :name, presence: true, format: { with: NAME_FORMAT, message: "can only use letters, numbers and spaces (2–60 characters)" }
  validates :key, uniqueness: { scope: :organization_id }
  validates :google_family, presence: true, format: { with: /\A[A-Za-z0-9+]+(:[A-Za-z0-9@.;]+)?\z/ }
  validate :not_a_built_in_font, :organization_limit, on: :create

  scope :ordered, -> { order(Arel.sql("LOWER(custom_fonts.name)")) }

  # One cheap query for the stylesheet cache-buster: "<count>-<last change>" or nil when there are none.
  def self.version
    count, updated = pick(Arel.sql("COUNT(*)"), Arel.sql("MAX(updated_at)"))
    count.to_i.zero? ? nil : "#{count}-#{updated.to_i}"
  end

  private

  def normalize_name = self.name = name.to_s.strip.squeeze(" ")

  def assign_key
    self.key = "custom_#{name.to_s.parameterize(separator: '_')}" if name.present?
  end

  def not_a_built_in_font
    errors.add(:name, "is already one of the built-in fonts") if UiFont::BUILT_IN.any? { |f| f.name.casecmp?(name.to_s) }
  end

  def organization_limit
    errors.add(:base, "You can add at most #{MAX_PER_ORGANIZATION} fonts") if CustomFont.count >= MAX_PER_ORGANIZATION
  end
end
