class CommentMention < ApplicationRecord
  include Tenant::Scoped

  belongs_to :comment
  belongs_to :user
end
