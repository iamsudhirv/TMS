module Comments
  # Resolves @username mentions to members of the comment's project and makes them watchers.
  class Mentions
    PATTERN = /(?<![\w@])@([a-z0-9_.]*[a-z0-9_])/i

    def self.sync(comment) = new(comment).call

    def initialize(comment) = @comment = comment

    def call
      users = mentioned_users
      @comment.comment_mentions.where.not(user_id: users.map(&:id)).destroy_all
      existing = @comment.comment_mentions.pluck(:user_id)
      users.each do |user|
        next if existing.include?(user.id)

        @comment.comment_mentions.create!(user: user)
        @comment.task.watch!(user)
      end
      users
    end

    private

    def mentioned_users
      names = @comment.body.scan(PATTERN).flatten.map(&:downcase).uniq.first(20)
      return [] if names.empty?

      User.where(username: names, id: @comment.task.project.project_memberships.select(:user_id)).to_a
    end
  end
end
