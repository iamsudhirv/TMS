module Tasks
  class CommentsController < BaseController
    before_action :set_task, only: :create
    before_action :set_comment, only: %i[edit update destroy]

    def create
      @comment = @task.comments.new(params.expect(comment: %i[body parent_id]).merge(user: current_user))
      authorize @comment
      if @comment.save
        Activities::Record.call(trackable: @task, action: "commented", current: { comment_id: @comment.id })
        respond_to do |format|
          format.turbo_stream
          format.html { redirect_to task_path(@task, anchor: "comment_#{@comment.id}"), notice: "Comment added." }
        end
      else
        respond_to do |format|
          format.turbo_stream do
            return redirect_to(task_path(@task), alert: @comment.errors.full_messages.to_sentence) if @comment.parent_id

            render :create, status: :unprocessable_entity
          end
          format.html { redirect_to task_path(@task), alert: @comment.errors.full_messages.to_sentence }
        end
      end
    end

    def edit
      authorize @comment, :update?
    end

    def update
      authorize @comment
      if @comment.update(params.expect(comment: [ :body ]).merge(edited_at: Time.current))
        respond_to do |format|
          format.turbo_stream
          format.html { redirect_to task_path(@task, anchor: "comment_#{@comment.id}"), notice: "Comment updated." }
        end
      else
        redirect_to task_path(@task), alert: @comment.errors.full_messages.to_sentence
      end
    end

    def destroy
      authorize @comment
      @comment.destroy!
      Activities::Record.call(trackable: @task, action: "comment_deleted", previous: { comment_id: @comment.id })
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to task_path(@task), notice: "Comment deleted." }
      end
    end

    private

    def set_comment
      @comment = Comment.find(params[:id])
      set_task(@comment.task_id)
    end
  end
end
