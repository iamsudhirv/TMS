# Jobs run outside any request: they must set their own tenant (Tenant.with(org) { ... }).
# Reset per-job context so nothing leaks between jobs on the same thread.
ActiveSupport.on_load(:active_job) do
  around_perform { |_job, block| Current.reset; block.call; Current.reset }
end
