class TaskCategory < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  COLORS = TaskStatus::COLORS

  has_many :tasks, dependent: :nullify

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :color, inclusion: { in: COLORS }

  scope :ordered, -> { order(:name) }
end
