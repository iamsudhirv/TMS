# Per-request (and per-job) context. Tenant context is always derived server-side
# from the authenticated user's membership – never from request params.
class Current < ActiveSupport::CurrentAttributes
  attribute :user, :organization, :membership, :bypass_tenant, :ip_address, :font_options

  def organization_id
    organization&.id
  end
end
