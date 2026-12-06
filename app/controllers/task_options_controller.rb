# Organization-level task statuses, categories and labels (permission: tasks.configure).
class TaskOptionsController < ApplicationController
  KINDS = { "statuses" => TaskStatus, "categories" => TaskCategory, "labels" => Label }.freeze

  before_action :ensure_default_statuses
  before_action :set_kind, except: :index

  def index
    authorize :task_option, :index?
    skip_policy_scope
    @tab = KINDS.key?(params[:tab]) ? params[:tab] : "statuses"
    @statuses = TaskStatus.ordered.to_a
    @categories = TaskCategory.ordered.to_a
    @labels = Label.ordered.to_a
    @counts = { "statuses" => Task.group(:task_status_id).count, "categories" => Task.group(:task_category_id).count, "labels" => TaskLabel.group(:label_id).count }
  end

  def create
    authorize :task_option, :create?
    record = @model.new(option_params)
    redirect_to task_options_path(tab: params[:kind]), record.save ? { notice: "#{@model.model_name.human} “#{record.name}” added." } : { alert: record.errors.full_messages.to_sentence }
  end

  def update
    authorize :task_option, :update?
    record = @model.find(params[:id])
    redirect_to task_options_path(tab: params[:kind]), record.update(option_params) ? { notice: "Saved “#{record.name}”." } : { alert: record.errors.full_messages.to_sentence }
  end

  def destroy
    authorize :task_option, :destroy?
    record = @model.find(params[:id])
    redirect_to task_options_path(tab: params[:kind]), record.destroy ? { notice: "Deleted “#{record.name}”." } : { alert: record.errors.full_messages.to_sentence }
  end

  # Drag-and-drop (or the up/down buttons) sends the full new order of the statuses.
  def reorder
    authorize :task_option, :update?
    ids = Array(params[:ids]).map(&:to_i)
    current = TaskStatus.ordered.pluck(:id)
    return head(:unprocessable_content) unless ids.sort == current.sort

    TaskStatus.transaction { ids.each_with_index { |id, index| TaskStatus.where(id: id).update_all(position: index) } }
    head :no_content
  end

  private

  def ensure_default_statuses = TaskStatus.ensure_defaults!

  def set_kind = @model = KINDS.fetch(params[:kind])

  def option_params
    keys = @model == TaskStatus ? %i[name color category] : %i[name color]
    params.expect(task_option: keys)
  end
end
