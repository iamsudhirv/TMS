class Permission < ApplicationRecord
  has_many :role_permissions, dependent: :destroy
  has_many :roles, through: :role_permissions

  validates :key, presence: true, uniqueness: true
  validates :resource, presence: true

  scope :grouped, -> { order(:resource, :key).group_by(&:resource) }
end
