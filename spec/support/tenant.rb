RSpec.configure do |config|
  config.include FactoryBot::Syntax::Methods
  config.include ActiveSupport::Testing::TimeHelpers
  config.include Devise::Test::IntegrationHelpers, type: :request
  config.include Devise::Test::IntegrationHelpers, type: :system

  config.before(:suite) { Rbac::Seeder.call }
  config.after { Current.reset }
end

# Run a block inside an organization's tenant context.
def in_tenant(organization, &block) = Tenant.with(organization, &block)
