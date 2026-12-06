# Renders the editor's "Preview" tab with exactly the same renderer used to display saved text.
class MarkdownPreviewsController < ApplicationController
  def create
    skip_authorization
    render json: { html: MarkdownRenderer.call(params[:text].to_s) }
  end
end
