# Headless policy for the organization's task statuses, categories and labels.
class TaskOptionPolicy < ApplicationPolicy
  def index? = can?("tasks.view")
  def manage? = can?("tasks.configure")
  def create? = manage?
  def update? = manage?
  def destroy? = manage?
end
