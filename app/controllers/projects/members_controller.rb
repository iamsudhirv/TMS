module Projects
  # the comments comes here
  class MembersController < ApplicationController
    before_action :set_project
    before_action :set_membership, only: %i[update destroy]

    def index
      authorize @project, :show?
      @pagy, @memberships = pagy(:offset, @project.project_memberships.includes(user: :avatar_attachment).order(:created_at), limit: 20)
      @candidates = candidates if policy(@project).manage_members?
    end

    def create
      authorize @project, :manage_members?
      membership = @project.project_memberships.new(params.expect(project_membership: %i[user_id project_role]))
      if membership.save
        Activities::Record.call(trackable: @project, action: "member_added", current: { user: membership.user.full_name, role: membership.project_role })
        redirect_to project_members_path(@project), notice: "#{membership.user.full_name} added to the project."
      else
        redirect_to project_members_path(@project), alert: membership.errors.full_messages.to_sentence
      end
    end

    def update
      authorize @project, :manage_members?
      new_role = params.expect(project_membership: [ :project_role ])[:project_role]
      if @membership.project_manager? && new_role != "manager"
        return redirect_to project_members_path(@project), alert: "Change the project manager in project settings first."
      end

      previous = @membership.project_role
      if @membership.update(project_role: new_role)
        Activities::Record.call(trackable: @project, action: "member_role_changed", previous: { user: @membership.user.full_name, role: previous }, current: { role: new_role })
        redirect_to project_members_path(@project), notice: "Role updated."
      else
        redirect_to project_members_path(@project), alert: @membership.errors.full_messages.to_sentence
      end
    end

    def destroy
      authorize @project, :manage_members?
      if @membership.destroy
        Activities::Record.call(trackable: @project, action: "member_removed", previous: { user: @membership.user.full_name })
        redirect_to project_members_path(@project), notice: "Member removed."
      else
        redirect_to project_members_path(@project), alert: @membership.errors.full_messages.to_sentence
      end
    end

    private

    def set_project = @project = policy_scope(Project).find(params[:project_id])

    def set_membership = @membership = @project.project_memberships.find(params[:id])

    def candidates
      User.where(id: Membership.active.select(:user_id)).where.not(id: @project.project_memberships.select(:user_id)).order(:first_name, :last_name)
    end
  end
end
