class Label < ApplicationRecord
  include Tenant::Scoped
  include Auditable

  COLORS = TaskStatus::COLORS

  has_many :task_labels, dependent: :destroy
  has_many :tasks, through: :task_labels

  validates :name, presence: true, length: { maximum: 30 }, uniqueness: { scope: :organization_id, case_sensitive: false }
  validates :color, inclusion: { in: COLORS }

  scope :ordered, -> { order(:name) }
end
