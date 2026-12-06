# Writes an ActivityLog row for create / update / destroy.
module Auditable
  extend ActiveSupport::Concern

  IGNORED_ATTRIBUTES = %w[updated_at created_at token_digest encrypted_password].freeze

  included do
    after_create_commit  { audit!("created", {}, audit_snapshot(attributes)) }
    after_update_commit  { audit_update }
    after_destroy_commit { audit!("deleted", audit_snapshot(attributes), {}) }
  end

  def audit_organization
    respond_to?(:organization) ? organization : nil
  end

  private

  def audit_update
    changes = saved_changes.except(*IGNORED_ATTRIBUTES)
    return if changes.empty?

    audit!("updated", changes.transform_values(&:first), changes.transform_values(&:last))
  end

  def audit_snapshot(attrs)
    attrs.except(*IGNORED_ATTRIBUTES)
  end

  def audit!(action, previous, current)
    Activities::Record.call(trackable: self, action: action, previous: previous, current: current)
  end
end
