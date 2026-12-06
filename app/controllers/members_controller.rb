class MembersController < ApplicationController
  before_action :set_membership, only: %i[edit update deactivate activate]

  def index
    authorize Membership
    @memberships = policy_scope(Membership).joins(:user).preload({ user: :avatar_attachment }, :role)
    @memberships = @memberships.where("users.first_name ILIKE :q OR users.last_name ILIKE :q OR users.email ILIKE :q", q: "%#{Membership.sanitize_sql_like(params[:q])}%") if params[:q].present?
    @memberships = @memberships.where(status: params[:status]) if params[:status].in?(Membership::STATUSES)
    @pagy, @memberships = pagy(:offset, @memberships.order("users.first_name", "users.last_name"), limit: 20)
    @invites_pagy, @pending_invitations = pagy(:offset, Invitation.pending.includes(:role).order(created_at: :desc), limit: 10, page_key: "invites_page") if policy(Invitation).index?
  end

  def edit
    authorize @membership
    @roles = policy_scope(Role).ordered
  end

  def update
    authorize @membership
    @roles = policy_scope(Role).ordered
    # role_id is validated against roles available to *this* organization by the model.
    if @membership.update(params.expect(membership: [ :role_id ]))
      redirect_to members_path, notice: "Role updated for #{@membership.user.full_name}."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def deactivate
    authorize @membership, :deactivate?
    if @membership.update(status: "inactive")
      redirect_to members_path, notice: "#{@membership.user.full_name} was deactivated."
    else
      redirect_to members_path, alert: @membership.errors.full_messages.to_sentence
    end
  end

  def activate
    authorize @membership, :deactivate?
    @membership.activate!
    redirect_to members_path, notice: "#{@membership.user.full_name} was reactivated."
  end

  private

  def set_membership = @membership = Membership.includes(:user, :role).find(params[:id])
end
