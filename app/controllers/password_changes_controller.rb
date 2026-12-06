class PasswordChangesController < ApplicationController
  def update
    skip_authorization
    if current_user.update_with_password(params.expect(user: %i[current_password password password_confirmation]))
      bypass_sign_in(current_user)
      redirect_to profile_path, notice: "Password changed."
    else
      @user = current_user
      render "profiles/edit", status: :unprocessable_entity
    end
  end
end
