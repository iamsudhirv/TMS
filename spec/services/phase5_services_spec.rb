require "rails_helper"

RSpec.describe "Phase 5 services" do
  describe TimeEntries::ParseDuration do
    {
      "1h 30m" => 90, "90m" => 90, "1.5" => 90, "1.5h" => 90, "2h" => 120, "1:30" => 90, "45 min" => 45, "0:05" => 5
    }.each { |input, minutes| it("parses #{input.inspect} as #{minutes}") { expect(described_class.call(input)).to eq(minutes) } }

    it "returns nil for junk" do
      [ "", nil, "abc", "h", "1:99", "-5" ].each { |v| expect(described_class.call(v)).to be_nil }
    end
  end

  describe Gantt::Layout do
    let!(:org) { create(:organization) }
    let(:project) { in_tenant(org) { create(:project, organization: org) } }
    let(:today) { Date.new(2026, 6, 10) }

    def make(attrs) = in_tenant(org) { create(:task, { organization: org, project: project }.merge(attrs)) }

    it "positions bars as percentages of the timeline, handles single-date and unscheduled tasks, and links dependencies" do
      a = make(start_date: today, due_date: today + 4)
      b = make(due_date: today + 10)
      c = make({})
      in_tenant(org) do
        TaskDependency.create!(task: b, depends_on: a)
        result = described_class.call(tasks: [ a, b, c ].map { |t| Task.find(t.id) }, scale: "day", today: today)
        bar_a, bar_b = result.bars
        one_day = 100.0 / result.days
        expect(bar_a.width_pct).to be_within(0.01).of(5 * one_day)
        expect(bar_b.width_pct).to be_within(0.01).of(one_day)
        expect(bar_b.x_pct - bar_a.x_pct).to be_within(0.01).of(10 * one_day)
        expect(bar_a.x_pct + bar_a.width_pct).to be < 100
        expect(result.unscheduled.map(&:id)).to eq([ c.id ])
        expect(result.links.size).to eq(1)
        expect(result.links.first).to include(from: a.reload.key, to: b.reload.key)
        expect(result.today_pct).to be_within(one_day).of(bar_a.x_pct + one_day / 2)
        expect(result.weeks.first[:x_pct]).to be_between(0, 100)
      end
    end

    it "asks for a minimum width that grows with the zoom level" do
      a = make(start_date: today, due_date: today + 60)
      in_tenant(org) do
        classes = %w[month week day].map { |scale| described_class.call(tasks: [ Task.find(a.id) ], scale: scale, today: today).min_width_class }
        expect(classes).to eq(classes.sort)
        expect(classes.uniq.size).to eq(3)
      end
    end
  end

  describe Reports::Tasks do
    it "counts only the scope it is given" do
      org = create(:organization)
      other = create(:organization)
      project = in_tenant(org) { create(:project, organization: org) }
      in_tenant(org) { create(:task, organization: org, project: project, due_date: Date.current - 2) }
      in_tenant(other) { create(:task, organization: other) }
      in_tenant(org) do
        report = described_class.call(scope: Task.all)
        expect(report).to include(total: 1, open: 1, done: 0, overdue: 1)
        expect(report[:by_status].sum { |s| s[:value] }).to eq(1)
        expect(report[:weekly].last[:created]).to eq(1)
      end
    end
  end
end
