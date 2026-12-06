class ProjectTag < ApplicationRecord
  include Tenant::Scoped

  belongs_to :project

  validates :name, presence: true, length: { maximum: 40 }, uniqueness: { scope: :project_id }
end
