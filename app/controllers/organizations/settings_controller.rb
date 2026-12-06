module Organizations
  class SettingsController < ApplicationController
    before_action :set_organization

    def edit
      authorize @organization, :settings?
    end

    def update
      authorize @organization, :settings?
      if @organization.update(settings_params)
        redirect_to edit_organizations_settings_path, notice: "Settings saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_organization = @organization = Organization.find(Current.organization_id)

    def settings_params
      params.expect(organization: [ :time_zone, :date_format, :working_hours_start, :working_hours_end, :legal_name, :tax_id, :registration_number, :company_size,
                                    :founded_year, :fiscal_year_start_month, :support_email, :time_format, :currency, :week_start, :default_task_priority,
                                    :default_project_visibility, :require_due_date, :require_hours_required, :due_reminders, :export_retention_days, :epic_label, :epic_label_plural, :story_label, :story_label_plural, working_days: [] ])
    end
  end
end
