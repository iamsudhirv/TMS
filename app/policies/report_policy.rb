# Headless policy for reports and analytics.
class ReportPolicy < ApplicationPolicy
  def show? = can?("reports.view")
end
