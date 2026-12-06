class ProfilesController < ApplicationController
  include StagesUploads

  def show
    skip_authorization
    @user = current_user
  end

  def edit
    skip_authorization
    @user = current_user
  end

  def update
    skip_authorization
    @user = current_user
    @user.avatar.purge if params[:remove_avatar] == "1"
    if @user.update(profile_params)
      photo = params.dig(:user, :avatar)
      result = photo.present? ? stage_upload(@user, "avatar", photo) : nil
      notice = result&.any? ? "Profile updated. Your photo is being processed." : "Profile updated."
      flash[:alert] = result.errors.to_sentence if result&.errors&.any?
      redirect_to profile_path, notice: notice
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def profile_params
    params.expect(user: %i[first_name last_name username phone department designation])
  end
end
