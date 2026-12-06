# Helpers for running code inside / outside a tenant context (jobs, console, seeds, specs).
module Tenant
  module_function

  def with(organization)
    previous = Current.organization
    Current.organization = organization
    yield
  ensure
    Current.organization = previous
  end

  # Explicitly bypass tenant filtering. Reserved for tenant resolution
  # (login, invitation lookup) and platform administration.
  def unscoped
    previous = Current.bypass_tenant
    Current.bypass_tenant = true
    yield
  ensure
    Current.bypass_tenant = previous
  end
end
