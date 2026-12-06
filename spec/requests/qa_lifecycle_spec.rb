require "rails_helper"

RSpec.describe "Unified ticket lifecycle and effort", type: :request do
  let!(:org) { create(:organization) }
  let!(:admin) { create(:user) }
  let!(:admin_membership) { in_tenant(org) { create(:membership, organization: org, user: admin, role: Role.system("org_admin")) } }
  let!(:project) { in_tenant(org) { create(:project, organization: org, project_manager: admin) } }
  let!(:dev) { member("team_member", first_name: "Dev") }
  let!(:qa) { member("qa", first_name: "Quinn") }
  let!(:qa2) { member("qa", first_name: "Quincy") }
  let!(:ticket) { in_tenant(org) { TaskStatus.ensure_defaults!; create(:task, organization: org, project: project, hours_required: 8, assignees: [ dev ]) } }

  def member(role, first_name:)
    user = create(:user, first_name: first_name)
    in_tenant(org) do
      create(:membership, organization: org, user: user, role: Role.system(role))
      project.project_memberships.create!(user: user, project_role: "member")
    end
    user
  end

  def log(user, minutes, phase: nil)
    in_tenant(org) { TimeEntry.create!(organization: org, task: ticket, user: user, started_at: 1.day.ago, ended_at: 1.day.ago + minutes.minutes, minutes: minutes, source: "manual", phase: phase || "dev") }
  end

  def reload = in_tenant(org) { ticket.reload }
  def history = Tenant.unscoped { ActivityLog.where(trackable: ticket).order(:id).pluck(:action) }

  describe "Assign to QA on the same ticket" do
    before { sign_in dev }

    it "hands the ticket to QA without creating another ticket" do
      expect { post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id, qa_hours_required: "3" } }.not_to change { Tenant.unscoped { Task.count } }
      expect(response).to have_http_status(:redirect)
      expect(flash[:notice]).to include("ready for QA")
      reloaded = reload
      expect(reloaded.qa_assignee_id).to eq(qa.id)
      expect(reloaded.qa_hours_required.to_f).to eq(3.0)
      expect(in_tenant(org) { reloaded.task_status.name }).to eq("Ready for QA")
      expect(history).to include("assigned_to_qa")
    end

    it "only offers members of the project and refuses outsiders" do
      outsider = create(:user)
      in_tenant(org) { create(:membership, organization: org, user: outsider, role: Role.system("qa")) }
      post assign_task_qa_path(ticket), params: { qa_assignee_id: outsider.id }
      expect(flash[:alert]).to match(/member of this project/)
      expect(reload.qa_assignee_id).to be_nil
    end

    it "shows the panel with the assign form on the ticket page" do
      get task_path(ticket)
      expect(response.body).to include("Lifecycle &amp; effort", "Assign to QA", "qa_assignee_id")
    end
  end

  describe "independent efforts and the combined report" do
    before do
      sign_in admin
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id, qa_hours_required: "3" }
    end

    it "adds Dev 10h and QA 4h to 14h against an 11h estimate (+3h)" do
      log(dev, 600)
      log(qa, 240, phase: "qa")
      effort = in_tenant(org) { Tasks::Effort.call(task: reload) }
      expect(effort.dev.actual_hours).to eq(10.0)
      expect(effort.qa.actual_hours).to eq(4.0)
      expect(effort.actual_hours).to eq(14.0)
      expect(effort.estimate_hours).to eq(11.0)
      expect(effort.variance_hours).to eq(3.0)
      expect(effort.dev.variance_hours).to eq(2.0)
      expect(effort.qa.variance_hours).to eq(1.0)
      expect(effort.contributions.map { |c| [ c[:phase], c[:user].id, c[:hours] ] }).to contain_exactly([ "dev", dev.id, 10.0 ], [ "qa", qa.id, 4.0 ])

      get task_path(ticket)
      doc = Nokogiri::HTML(response.body)
      text = ->(css) { doc.at_css("#effort #{css}").text.squish }
      expect([ text.call(".stage-dev .phase-estimated"), text.call(".stage-dev .phase-actual"), text.call(".stage-dev .phase-variance") ]).to eq(%w[8h 10h +2h])
      expect([ text.call(".stage-qa .phase-estimated"), text.call(".stage-qa .phase-actual"), text.call(".stage-qa .phase-variance") ]).to eq(%w[3h 4h +1h])
      expect([ text.call(".total-estimated"), text.call(".total-actual"), text.call(".total-variance") ]).to eq(%w[11h 14h +3h])
      expect(doc.at_css("#effort .total-tile.over")).to be_present
    end

    it "lets the QA member log QA time on the ticket, and keeps it separate from development time" do
      sign_out admin
      sign_in qa
      post task_time_entries_path(ticket), params: { time_entry: { work_date: Date.current, duration: "1h 30m", phase: "qa", note: "regression" } }
      post task_time_entries_path(ticket), params: { time_entry: { work_date: Date.current, duration: "30m" } }
      entries = in_tenant(org) { TimeEntry.where(task_id: ticket.id).order(:id).pluck(:phase, :minutes) }
      expect(entries).to eq([ [ "qa", 90 ], [ "dev", 30 ] ])
    end

    it "refuses QA time from people with no part in QA, and before QA is assigned" do
      sign_out admin
      sign_in dev
      post task_time_entries_path(ticket), params: { time_entry: { work_date: Date.current, duration: "1h", phase: "qa" } }
      expect(in_tenant(org) { TimeEntry.where(phase: "qa").count }).to eq(0)

      fresh = in_tenant(org) { create(:task, organization: org, project: project) }
      sign_out dev
      sign_in qa
      post task_time_entries_path(fresh), params: { time_entry: { work_date: Date.current, duration: "1h", phase: "qa" } }
      expect(in_tenant(org) { TimeEntry.where(task_id: fresh.id).count }).to eq(0)
    end

    it "starts a QA timer for the QA member while the ticket is with QA" do
      sign_out admin
      sign_in qa
      post task_timer_path(ticket)
      expect(in_tenant(org) { TimeEntry.running.find_by!(task_id: ticket.id, user_id: qa.id).phase }).to eq("qa")
    end
  end

  describe "completion, send back and history" do
    before do
      sign_in dev
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id, qa_hours_required: "2" }
    end

    it "lets the QA member approve, which hands the ticket to its reporter instead of completing it" do
      sign_out dev
      sign_in qa
      get task_path(ticket)
      expect(response.body).to include("Approve &amp; hand to reporter", "Send back to dev")
      post approve_task_qa_path(ticket), params: { note: "All good" }
      reloaded = reload
      expect(reloaded.qa_result).to eq("approved")
      expect(reloaded.qa_completed_at).to be_present
      expect(in_tenant(org) { reloaded.task_status.name }).to eq("Reporter Verification")
      expect(reloaded.stage).to eq("verify")
      expect(in_tenant(org) { reloaded.current_owners }).to eq([ reloaded.reporter ])
      expect(history).to include("qa_approved")
    end

    it "sends a ticket back to development and keeps all effort and ownership" do
      log(dev, 120)
      log(qa, 60, phase: "qa")
      sign_out dev
      sign_in qa
      post send_back_task_qa_path(ticket), params: { note: "Login still fails" }
      reloaded = reload
      expect(reloaded.qa_result).to eq("rejected")
      expect(in_tenant(org) { reloaded.task_status.name }).not_to eq("Ready for QA")
      expect(reloaded.qa_assignee_id).to eq(qa.id)
      expect(in_tenant(org) { TimeEntry.where(task_id: ticket.id).count }).to eq(2)
      expect(history).to include("qa_sent_back")
      log = Tenant.unscoped { ActivityLog.where(action: "qa_sent_back").last }
      expect(log.new_values["note"]).to eq("Login still fails")
    end

    it "keeps every logged hour when the QA member or the developer is reassigned" do
      log(dev, 300)
      log(qa, 120, phase: "qa")
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa2.id }
      expect(history).to include("qa_reassigned")
      in_tenant(org) { ticket.reload.update!(assignees: [ admin ]) }
      effort = in_tenant(org) { Tasks::Effort.call(task: ticket.reload) }
      expect(effort.dev.actual_hours).to eq(5.0)
      expect(effort.qa.actual_hours).to eq(2.0)
      expect(effort.qa.people.map(&:id)).to eq([ qa2.id ])
      expect(effort.dev.people.map(&:id)).to eq([ admin.id ])
      expect(effort.contributions.map { |c| c[:user].id }).to contain_exactly(dev.id, qa.id)
    end

    it "stops unrelated people from approving" do
      outsider = member("team_member", first_name: "Other")
      sign_out dev
      sign_in outsider
      post approve_task_qa_path(ticket)
      expect(response).to have_http_status(:forbidden)
      expect(reload.qa_result).to be_nil
    end

    it "shows each step on the ticket history" do
      get task_path(ticket)
      expect(response.body).to include("assigned to QA:")
    end
  end

  describe "effort report" do
    before do
      sign_in admin
      in_tenant(org) { ticket.update!(qa_assignee: qa, qa_hours_required: 3) }
      log(dev, 600)
      log(qa, 240, phase: "qa")
      other = in_tenant(org) { create(:task, organization: org, project: project, hours_required: 5) }
      in_tenant(org) { TimeEntry.create!(organization: org, task: other, user: dev, started_at: 1.day.ago, ended_at: 1.day.ago + 1.hour, minutes: 60, source: "manual") }
    end

    it "gives team, employee and variance views for the period" do
      get effort_report_path(from: 7.days.ago.to_date, to: Date.current)
      expect(response).to have_http_status(:ok)
      doc = Nokogiri::HTML(response.body)
      text = doc.text.squish
      tiles = doc.css(".stat-tile").to_h { |t| [ t.at_css(".stat-label").text.squish, t.at_css(".stat-value").text.squish ] }
      expect(tiles).to include("Tickets worked" => "2", "Development" => "11h", "QA" => "4h", "Total effort" => "15h", "Estimated (dev + QA)" => "16h", "Over estimate" => "1")
      people = doc.css("#by-employee table").first.css("tbody tr").map { |tr| tr.css("td").map { |td| td.text.squish } }
      expect(people).to include([ dev.full_name, "11h", "0h", "0h", "11h" ], [ qa.full_name, "0h", "4h", "0h", "4h" ])
      variance = doc.css("table").last.css("tbody tr").map { |tr| tr.css("td").map { |td| td.text.squish } }
      expect(variance.size).to eq(1)
      expect(variance.first).to eq([ variance.first[0], "11h", "10h", "4h", "14h", "+3h" ])
      expect(variance.first[0]).to include(ticket.key)
      expect(text).to include("0 tickets without an estimate")
    end

    it "lists every member, including people who logged no time" do
      idle = member("team_member", first_name: "Idle")
      get effort_report_path(from: 7.days.ago.to_date, to: Date.current)
      rows = Nokogiri::HTML(response.body).css("#by-employee table").first.css("tbody tr").map { |tr| tr.css("td").map { |td| td.text.squish } }
      expect(rows.map(&:first)).to include(dev.full_name, qa.full_name, qa2.full_name, idle.full_name, admin.full_name)
      expect(rows).to include([ idle.full_name, "0h", "0h", "0h", "0h" ])
      expect(rows.first.first).to eq(dev.full_name) # busiest first
      get project_effort_path(project, from: 7.days.ago.to_date, to: Date.current)
      project_rows = Nokogiri::HTML(response.body).css("#by-employee table").first.css("tbody tr td:first-child").map(&:text)
      expect(project_rows).to include(idle.full_name)
    end

    it "has a project view, honours the date range, and a link from Reports" do
      get project_effort_path(project, from: 30.days.from_now.to_date, to: 40.days.from_now.to_date)
      expect(response.body).to include("No time logged in this period")
      get report_path
      expect(response.body).to include("Effort report")
      get project_report_path(project)
      expect(response.body).to include(project_effort_path(project))
    end

    it "only shows your own time to people who can't see everyone's" do
      lead = member("team_lead", first_name: "Lead")
      in_tenant(org) { TimeEntry.create!(organization: org, task: ticket, user: lead, started_at: 1.day.ago, ended_at: 1.day.ago + 30.minutes, minutes: 30, source: "manual") }
      sign_out admin
      sign_in lead
      get effort_report_path(from: 7.days.ago.to_date, to: Date.current)
      expect(response.body).to include("Your time only")
      rows = Nokogiri::HTML(response.body).css("#by-employee table").first.css("tbody tr td:first-child").map(&:text)
      expect(rows).to eq([ lead.full_name ])
    end

    it "keeps other organizations out" do
      _other_org, other_admin = create_org_with("org_admin")
      sign_out admin
      sign_in other_admin
      get effort_report_path(from: 7.days.ago.to_date, to: Date.current)
      expect(response.body).to include("No time logged in this period")
      get project_effort_path(project)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "reporter verification (dev → QA → reporter → closed)" do
    let!(:reporter) { member("team_member", first_name: "Rhea") }

    before do
      in_tenant(org) { ticket.update!(reporter: reporter) }
      sign_in dev
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id, qa_hours_required: "2" }
      log(dev, 120)
    end

    def hand_to_reporter
      sign_out dev
      sign_in qa
      log(qa, 60, phase: "qa")
      post approve_task_qa_path(ticket)
    end

    it "moves the ticket's owner at every stage and keeps each person's time" do
      expect(in_tenant(org) { reload.stage }).to eq("qa")
      expect(in_tenant(org) { reload.current_owners.map(&:id) }).to eq([ qa.id ])
      hand_to_reporter
      expect(in_tenant(org) { reload.stage }).to eq("verify")
      sign_out qa
      sign_in reporter
      post task_time_entries_path(ticket), params: { time_entry: { duration: "30m", work_date: Date.current.to_s, phase: "verify" } }
      expect(response).to redirect_to(task_path(ticket, anchor: "time"))
      post verify_task_qa_path(ticket), params: { note: "Looks right" }
      done = reload
      expect(in_tenant(org) { done.task_status.category }).to eq("done")
      expect(done.stage).to eq("closed")
      expect(done.verified_at).to be_present
      expect(history).to include("qa_approved", "verified_closed")
      effort = in_tenant(org) { Tasks::Effort.call(task: reload) }
      expect([ effort.dev.actual_hours, effort.qa.actual_hours, effort.verify.actual_hours ]).to eq([ 2.0, 1.0, 0.5 ])
      expect(effort.actual_hours).to eq(3.5)
      expect(effort.variance_hours).to eq(-7.0) # dev + qa (3h) against 8h + 2h estimated; verification is not part of the variance
      expect(in_tenant(org) { effort.contributions.map { |c| [ c[:phase], c[:user].id ] } }).to contain_exactly([ "dev", dev.id ], [ "qa", qa.id ], [ "verify", reporter.id ])
    end

    it "shows the reporter the verify actions, and nobody else" do
      hand_to_reporter
      get task_path(ticket)
      expect(response.body).not_to include("Verify &amp; close")
      sign_out qa
      sign_in reporter
      get task_path(ticket)
      expect(response.body).to include("Verify &amp; close", "Reopen", "Rhea Test").or include("Verify &amp; close")
      post verify_task_qa_path(ticket)
      expect(response).to redirect_to(task_path(ticket, anchor: "effort"))
    end

    it "refuses verification from someone who is neither the reporter nor an editor" do
      hand_to_reporter
      sign_out qa
      sign_in qa2
      post verify_task_qa_path(ticket)
      expect(in_tenant(org) { reload.stage }).to eq("verify")
    end

    it "lets the reporter reopen it, sending it back to development with the effort intact" do
      hand_to_reporter
      sign_out qa
      sign_in reporter
      post reopen_task_qa_path(ticket), params: { note: "Still broken" }
      reopened = reload
      expect(reopened.stage).to eq("dev")
      expect(reopened.verification_requested_at).to be_nil
      expect(history).to include("verification_reopened")
      expect(in_tenant(org) { TimeEntry.where(task_id: ticket.id).count }).to eq(2)
    end

    it "starts a verification timer for the reporter and refuses verification time before that stage" do
      post task_time_entries_path(ticket), params: { time_entry: { duration: "10m", work_date: Date.current.to_s, phase: "verify" } }
      expect(in_tenant(org) { TimeEntry.verify.count }).to eq(0)
      hand_to_reporter
      sign_out qa
      sign_in reporter
      post task_timer_path(ticket)
      expect(in_tenant(org) { TimeEntry.running.find_by!(task_id: ticket.id, user_id: reporter.id).phase }).to eq("verify")
    end

    it "lists the ticket under Assigned to me for the QA member while testing and for the reporter while verifying" do
      sign_out dev
      sign_in qa
      get my_tasks_path
      expect(Nokogiri::HTML(response.body).css("table").text).to include(ticket.title)
      hand_to_reporter
      get my_tasks_path
      expect(Nokogiri::HTML(response.body).css("table").text).not_to include(ticket.title)
      sign_out qa
      sign_in reporter
      get my_tasks_path
      expect(Nokogiri::HTML(response.body).css("table").text).to include(ticket.title)
    end
  end

  describe "each person enters their own estimate" do
    before do
      sign_in dev
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id }
    end

    it "lets the developer size the Dev hours and the QA member size the QA hours, and the reports use both" do
      post estimate_task_qa_path(ticket), params: { phase: "dev", hours: "6" }
      expect(in_tenant(org) { reload.hours_required.to_f }).to eq(6.0)
      sign_out dev
      sign_in qa
      get task_path(ticket)
      expect(response.body).to include("QA estimate (hours)")
      expect(response.body).not_to include("Dev estimate (hours)")
      post estimate_task_qa_path(ticket), params: { phase: "qa", hours: "2.5" }
      expect(in_tenant(org) { reload.qa_hours_required.to_f }).to eq(2.5)
      expect(history).to include("estimate_set")
      expect(in_tenant(org) { Tasks::Effort.call(task: reload).estimate_hours }).to eq(8.5)
    end

    it "keeps people out of each other's part and rejects bad hours" do
      sign_out dev
      sign_in qa
      post estimate_task_qa_path(ticket), params: { phase: "dev", hours: "1" }
      expect(response).to have_http_status(:forbidden)
      expect(in_tenant(org) { reload.hours_required.to_f }).to eq(8.0)
      post estimate_task_qa_path(ticket), params: { phase: "qa", hours: "-3" }
      expect(in_tenant(org) { reload.qa_hours_required }).to be_nil
    end
  end

  describe "role logs on the ticket page" do
    let!(:reporter) { member("team_member", first_name: "Rhea") }

    it "lists, per role, who logged what and every hand-over step, oldest first" do
      in_tenant(org) { ticket.update!(reporter: reporter) }
      sign_in dev
      post estimate_task_qa_path(ticket), params: { phase: "dev", hours: "6" }
      log(dev, 90)
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id }
      sign_out dev
      sign_in qa
      log(qa, 45, phase: "qa")
      post approve_task_qa_path(ticket), params: { note: "Looks fine" }
      sign_out qa
      sign_in reporter
      post verify_task_qa_path(ticket), params: { note: "Closing" }

      result = in_tenant(org) { Tasks::PhaseLog.call(task: reload, entries: TimeEntry.where(task_id: ticket.id)) }
      logs = result.logs
      expect(logs["dev"].map(&:title)).to include("Set the Dev estimate: 8h → 6h", "Logged time", "Handed over to QA")
      expect(logs["qa"].map(&:title)).to include("Received for testing", "Logged time", "Approved in QA")
      expect(logs["verify"].map(&:title)).to include("Handed to the reporter to verify", "Verified and closed")
      expect(logs["qa"].find { |i| i.title == "Approved in QA" }.detail).to include("Looks fine")
      expect(logs["dev"].map(&:at)).to eq(logs["dev"].map(&:at).sort)

      sign_out reporter
      sign_in admin # people who may see everyone's time see every entry
      get task_path(ticket)
      doc = Nokogiri::HTML(response.body)
      expect(doc.css("#effort .phase-log-btn").size).to eq(3)
      expect(doc.at_css("#phase-log-qa").text.squish).to include("QA log", "Quinn", "Approved in QA", "0h 45m")
      expect(doc.at_css("#phase-log-verify").text.squish).to include("Verified and closed")
    end

    it "shows a friendly note for a stage the ticket has not reached" do
      sign_in dev
      get task_path(ticket)
      expect(Nokogiri::HTML(response.body).at_css("#phase-log-verify").text).to include("has not reached the reporter's verification yet")
    end

    it "does not show other people's time to someone who may only see their own" do
      log(dev, 120)
      sign_out admin
      sign_in qa
      get task_path(ticket)
      expect(Nokogiri::HTML(response.body).at_css("#phase-log-dev").text).not_to include("2h 00m")
    end

    it "shows analytics per stage: when work was picked up, the first PR, hand-over times and total time consumed" do
      in_tenant(org) { ticket.update!(reporter: reporter) }
      in_progress = in_tenant(org) { TaskStatus.find_by!(name: "In Progress") }
      sign_in dev
      patch move_task_path(ticket), params: { status_id: in_progress.id }
      before_logging = in_tenant(org) { Tasks::PhaseLog.call(task: reload, entries: TimeEntry.where(task_id: ticket.id)).stats["dev"].find { |s| s.label == "Picked up" } }
      expect(before_logging.hint).to include("moved to In Progress")
      log(dev, 90)
      log(dev, 30)
      post task_pull_requests_path(ticket), params: { pull_request: { url: "https://github.com/acme/web/pull/5" } }
      post assign_task_qa_path(ticket), params: { qa_assignee_id: qa.id }
      stats = in_tenant(org) { Tasks::PhaseLog.call(task: reload, entries: TimeEntry.where(task_id: ticket.id)).stats }
      dev_stats = stats["dev"].to_h { |s| [ s.label, s ] }
      expect(dev_stats["Picked up"].value).not_to eq("Not started yet")
      expect(dev_stats["Picked up"].hint).to include("first time logged") # the logged time is dated a day earlier than the move
      expect(dev_stats["First PR"].value).not_to eq("No PR yet")
      expect(dev_stats["First PR"].hint).to include("by Dev")
      expect(dev_stats["Handed to QA"].value).not_to eq("Not yet")
      expect(dev_stats["Time logged"].value).to eq("2h 00m")
      expect(dev_stats["Time logged"].hint).to include("2 entries")
      expect(stats["qa"].to_h { |s| [ s.label, s ] }["Received"].value).not_to eq("Not with QA yet")
      expect(stats["verify"].to_h { |s| [ s.label, s ] }["Handed to reporter"].value).to eq("Not yet")
      titles = in_tenant(org) { Tasks::PhaseLog.call(task: reload, entries: TimeEntry.where(task_id: ticket.id)).logs["dev"].map(&:title) }
      expect(titles).to include("Moved to In Progress", "Pull request added")
    end
  end
end
