module Rbac
  # Idempotent: safe to run on every deploy and from registration.
  class Seeder
    def self.call = new.call

    def call
      ActiveRecord::Base.transaction do
        Catalog::PERMISSIONS.each do |resource, perms|
          perms.each do |key, description|
            Permission.find_or_create_by!(key: key) { |p| p.resource = resource; p.description = description }
          end
        end

        by_key = Permission.all.index_by(&:key)
        Catalog::ROLES.each do |attrs|
          role = Role.find_or_initialize_by(organization_id: nil, key: attrs[:key])
          role.assign_attributes(name: attrs[:name], description: attrs[:description], rank: attrs[:rank], system: true)
          role.save!(validate: false) if role.new_record?
          # System roles are protected from edits through the model; sync the join table directly.
          wanted = attrs[:permissions].map { |k| by_key.fetch(k).id }
          existing = role.role_permissions.pluck(:permission_id)
          RolePermission.where(role_id: role.id, permission_id: existing - wanted).delete_all
          (wanted - existing).each { |pid| RolePermission.create!(role_id: role.id, permission_id: pid) }
        end
      end
    end
  end
end
