class PreferencesController < ApplicationController
  NOTIFICATION_KEYS = %w[email_task_assigned email_comments email_mentions email_deadlines email_status_changes].freeze

  def edit
    skip_authorization
    @user = current_user
  end

  def update
    skip_authorization
    @user = current_user
    prefs = NOTIFICATION_KEYS.index_with { |k| params.dig(:preferences, k) == "1" }
    prefs["font_family"] = UiFont.key_for(params.dig(:preferences, :font_family))
    prefs["font_size"] = UiFont::SIZES.key?(params.dig(:preferences, :font_size).to_s) ? params.dig(:preferences, :font_size).to_s : nil
    prefs["font_weight"] = UiFont::WEIGHTS.key?(params.dig(:preferences, :font_weight).to_s) ? params.dig(:preferences, :font_weight).to_s : nil
    @user.assign_attributes(time_zone: params.dig(:user, :time_zone).presence, preferences: @user.preferences.merge(prefs))
    if @user.save
      redirect_to edit_preferences_path, notice: "Preferences saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end
end
