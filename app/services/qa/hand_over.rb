module Qa
  # The ticket lifecycle on a single ticket: Development → "Ready for QA" (assign / reassign a QA member) → approved by QA, which
  # hands it to the reporter ("Reporter Verification") → verified and closed, or sent back to development at either check. Efforts stay on the ticket throughout; every step is written to the ticket's history.
  class HandOver
    Result = Struct.new(:success?, :error, keyword_init: true)

    def self.assign(...) = new(...).assign
    def self.approve(...) = new(...).approve
    def self.send_back(...) = new(...).send_back
    def self.verify(...) = new(...).verify
    def self.reopen(...) = new(...).reopen

    def initialize(task:, user:, qa_assignee_id: nil, qa_hours: nil, note: nil)
      @task = task
      @user = user
      @qa_assignee_id = qa_assignee_id.presence&.to_i
      @qa_hours = qa_hours
      @note = note.to_s.strip.presence&.first(500)
    end

    def assign
      return failure("Choose who should test this ticket.") unless @qa_assignee_id

      previous = @task.qa_assignee
      Task.transaction do
        @task.assign_attributes(qa_assignee_id: @qa_assignee_id, qa_assigned_at: Time.current, qa_result: nil, qa_completed_at: nil)
        @task.qa_hours_required = @qa_hours if @qa_hours.present?
        @task.task_status = TaskStatus.ready_for_qa! unless @task.task_status.name.casecmp?(TaskStatus::READY_FOR_QA)
        raise ActiveRecord::Rollback unless @task.save
      end
      return failure(@task.errors.full_messages.to_sentence) if @task.errors.any?

      record(previous ? "qa_reassigned" : "assigned_to_qa", previous: { qa: previous&.full_name }, current: { qa: @task.qa_assignee.full_name, qa_hours: @task.qa_hours_required&.to_f })
      Result.new(success?: true)
    end

    def approve
      return failure("This ticket has not been assigned to QA.") unless @task.qa_assignee_id

      return failure("The ticket needs a reporter to verify it.") unless @task.reporter_id

      @task.verification_requested_at = Time.current
      @task.verified_at = nil
      finish("approved", TaskStatus.awaiting_verification!, "qa_approved", extra: { next_owner: @task.reporter.full_name })
    end

    # The reporter checks the finished work and closes the ticket.
    def verify
      return failure("This ticket is not waiting for verification.") unless @task.awaiting_verification?

      @task.assign_attributes(verified_at: Time.current, verification_requested_at: nil, task_status: TaskStatus.completed)
      return failure(@task.errors.full_messages.to_sentence) unless @task.save

      record("verified_closed", current: { note: @note, status: @task.task_status.name }.compact)
      Result.new(success?: true)
    end

    # Not good enough: the ticket goes back to development.
    def reopen
      return failure("This ticket is not waiting for verification.") unless @task.awaiting_verification?

      @task.assign_attributes(verification_requested_at: nil, qa_result: "rejected", qa_completed_at: nil, task_status: TaskStatus.back_to_development)
      return failure(@task.errors.full_messages.to_sentence) unless @task.save

      record("verification_reopened", current: { note: @note, status: @task.task_status.name }.compact)
      Result.new(success?: true)
    end

    def send_back
      return failure("This ticket has not been assigned to QA.") unless @task.qa_assignee_id

      finish("rejected", TaskStatus.back_to_development, "qa_sent_back")
    end

    private

    def finish(result, status, action, extra: {})
      @task.assign_attributes(qa_result: result, qa_completed_at: result == "approved" ? Time.current : nil, task_status: status)
      return failure(@task.errors.full_messages.to_sentence) unless @task.save

      record(action, current: { note: @note, status: status.name }.merge(extra).compact)
      Result.new(success?: true)
    end

    def record(action, previous: {}, current: {})
      Activities::Record.call(trackable: @task, action: action, previous: previous.compact, current: current.compact, user: @user)
    end

    def failure(message) = Result.new(success?: false, error: message)
  end
end
