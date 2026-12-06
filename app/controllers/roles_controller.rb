class RolesController < ApplicationController
  before_action :set_role, only: %i[show edit update destroy]

  def index
    authorize Role
    @roles = policy_scope(Role).ordered.includes(:permissions)
    @member_counts = Membership.active.group(:role_id).count
  end

  def show
    authorize @role
    @permissions = Permission.grouped
  end

  def new
    @role = Role.new(organization: Current.organization)
    authorize @role
    @permissions = Permission.grouped
  end

  def create
    @role = Role.new(role_params.merge(organization: Current.organization, system: false))
    authorize @role
    if @role.save
      redirect_to roles_path, notice: "Role created."
    else
      @permissions = Permission.grouped
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    authorize @role
    @permissions = Permission.grouped
  end

  def update
    authorize @role
    if @role.update(role_params)
      Activities::Record.call(trackable: @role, action: "permissions_changed", current: { permissions: @role.permissions.pluck(:key) })
      redirect_to roles_path, notice: "Role updated."
    else
      @permissions = Permission.grouped
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    authorize @role
    if @role.destroy
      redirect_to roles_path, notice: "Role deleted."
    else
      redirect_to roles_path, alert: @role.errors.full_messages.to_sentence
    end
  end

  private

  # Only roles visible to this organization can be loaded (system roles + own custom roles).
  def set_role = @role = policy_scope(Role).find(params[:id])

  def role_params
    params.expect(role: [ :name, :description, permission_ids: [] ])
  end
end
