class ProjectCategory < ApplicationRecord
  include Tenant::Scoped

  has_many :projects, dependent: :nullify

  validates :name, presence: true, length: { maximum: 60 }, uniqueness: { scope: :organization_id, case_sensitive: false }
end
