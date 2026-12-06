class SearchesController < ApplicationController
  LIMIT = 10

  def show
    skip_authorization
    @query = params[:q].to_s.strip.first(100)
    @results = {}
    return if @query.length < 2

    like = "%#{ActiveRecord::Base.sanitize_sql_like(@query)}%"
    @results[:projects] = policy_scope(Project).where("projects.name ILIKE :q OR projects.code ILIKE :q OR projects.description ILIKE :q", q: like).order(:name).limit(LIMIT)
    @results[:tasks] = policy_scope(Task).includes(:project, :task_status)
                                         .where("tasks.title ILIKE :q OR tasks.description ILIKE :q OR CONCAT(UPPER(projects.code), '-', tasks.number) = :key", q: like, key: @query.upcase)
                                         .joins(:project).order(updated_at: :desc).limit(LIMIT)
    visible_tasks = policy_scope(Task).select(:id)
    @results[:comments] = Comment.where(task_id: visible_tasks).where("comments.body ILIKE ?", like).includes(:user, :task).recent.limit(LIMIT) if policy(Task).index?
    if policy_context.can?("users.view")
      @results[:people] = User.where(id: Membership.active.select(:user_id))
                              .where("users.first_name ILIKE :q OR users.last_name ILIKE :q OR users.username ILIKE :q OR users.email ILIKE :q OR CONCAT(users.first_name, ' ', users.last_name) ILIKE :q", q: like)
                              .order(:first_name).limit(LIMIT)
    end
  end
end
