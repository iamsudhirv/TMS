# Public marketing home page at "/". Signed-in people see it too, with a button to their dashboard.
class HomeController < PublicController
  layout "landing"

  def show; end
end
