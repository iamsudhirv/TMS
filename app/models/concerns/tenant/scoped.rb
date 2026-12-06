# Include in every tenant-owned model. Fails closed: with no tenant context
# (and no explicit Tenant.unscoped) queries return nothing.
module Tenant::Scoped
  extend ActiveSupport::Concern

  included do
    belongs_to :organization

    default_scope do
      if Current.bypass_tenant
        all
      elsif Current.organization_id
        where(organization_id: Current.organization_id)
      else
        where("1 = 0")
      end
    end

    before_validation :assign_current_tenant, on: :create
    validate :tenant_matches_current_context, on: :create
  end

  private

  def assign_current_tenant
    self.organization ||= Current.organization
  end

  def tenant_matches_current_context
    return if Current.bypass_tenant || organization_id.blank? || Current.organization_id.nil?

    errors.add(:organization, "does not match the current organization") if organization_id != Current.organization_id
  end
end
