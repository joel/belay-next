# frozen_string_literal: true

RSpec.describe Belay::Domain::Planner do
  subject(:planner) { described_class.new(schedule:, reader: true) }

  let(:schedule) { Belay::Domain::Schedule.new(at: "10:30") }
  let(:now) { DomainHelpers::NOON }

  def plan(releases, care: self.care, service: self.service, **more) = planner.plan(service, care, releases, now:, **more)
  def due(releases, care: self.care, service: self.service, **more) = planner.due(service, care, releases, now:, **more)

  it "has nothing to do when nothing is newer" do
    expect(plan([release("1.0.0"), release("0.9.0")])).to be_nil
  end

  it "goes to the newest release of the running line first, and names the lines after it" do
    plan = plan([release("1.0.1"), release("1.1.0"), release("2.0.0"), release("2.1.0"), release("3.0.0")])
    expect(plan).to have_attributes(id: "1.1.0", major: false, blocked: nil)
    expect(plan.later.map(&:to_s)).to eq %w[2.1.0 3.0.0]
  end

  it "never jumps over a line, however many releases the next one has" do
    expect(plan([release("2.0.0")] + (0..40).map { release("3.#{it}.0") }).id).to eq "2.0.0"
  end

  describe "waiting" do
    it "counts from the day Belay first saw the release, not from the date its publisher gives" do
      plan = plan([release("1.0.1", seen: 0, published_at: Time.new(1970, 1, 1))])
      expect(plan.slot).to eq Time.new(2027, 1, 14, 10, 30)
    end

    it "installs the newest release that is ready, even when a newer one comes out every day" do
      daily = (0..30).map { release("1.0.#{31 - it}", seen: it) }
      expect(due(daily).id).to eq "1.0.28"
    end

    it "promises the release that will be ready at that time" do
      expect(plan([release("1.0.1", seen: 9), release("1.0.2", seen: 2.5)])).to have_attributes(id: "1.0.2", slot: Time.new(2027, 1, 11, 10, 30))
    end
  end

  describe "decisions of the owner" do
    it "skips a release and the older ones of its line" do
      expect(plan([release("1.0.1"), release("1.1.0")], care: care(skips: {"1.1.0" => "you skipped it"}))).to be_nil
    end

    it "still offers a security fix for the running line after a major version was skipped" do
      plan = plan([release("1.0.1"), release("2.0.0")], care: care(skips: {"2.0.0" => "you skipped it"}))
      expect(plan).to have_attributes(id: "1.0.1", blocked: nil)
    end

    it "does not install by itself while paused, manual, watched or new" do
      newer = [release("1.0.1")]
      expect(plan(newer, paused: true).blocked).to eq :paused
      expect(plan(newer, care: care(paused: true)).blocked).to eq :paused
      expect(plan(newer, service: service(mode: :manual)).blocked).to eq :manual
      expect(plan(newer, service: service(mode: :watch)).blocked).to eq :watch
      expect(plan(newer, care: care(adopted_at: nil)).blocked).to eq :new
      expect(due(newer, paused: true)).to be_nil
    end
  end

  describe "a release that failed" do
    let(:burnt) { care(holds: {"1.1.0" => "it did not start"}) }

    it "stays on hold until a newer one of its line is out" do
      expect(plan([release("1.0.1"), release("1.1.0")], care: burnt)).to have_attributes(id: "1.1.0", blocked: :held, slot: nil)
      expect(plan([release("1.1.0"), release("1.1.1")], care: burnt)).to have_attributes(id: "1.1.1", blocked: nil)
    end

    it "does not stand in the way of the next line" do
      expect(plan([release("1.1.0"), release("2.0.0")], care: burnt).id).to eq "2.0.0"
    end
  end

  describe "a major version" do
    let(:major) { [release("2.0.0")] }

    it "waits for the owner when nobody reads its notes, or when they want to be asked" do
      expect(described_class.new(schedule:).plan(service, care, major, now:).blocked).to eq :asks
      expect(plan(major, service: service(majors: :ask)).blocked).to eq :asks
    end

    it "never goes in unread, whatever kept the reader from reading it" do
      expect(plan(major).blocked).to eq :unread
      expect(due(major)).to be_nil
      expect(due(major, opinions: {"2.0.0" => opinion}).id).to eq "2.0.0"
    end

    it "waits when the reader advises against it" do
      expect(plan(major, opinions: {"2.0.0" => opinion(:hold)}).blocked).to eq :review
    end

    it "goes in by itself only when every step was allowed beforehand" do
      rename = Belay::Domain::Step.new(kind: :rename_env, service: "app", name: "SMTP_HOST", to: "MAIL_HOST")
      opinions = {"2.0.0" => opinion(steps: [rename])}
      expect(plan(major, opinions:).blocked).to eq :review
      expect(plan(major, opinions:, service: service(may_change: %w[SMTP_HOST MAIL_HOST])).blocked).to be_nil
    end
  end

  describe "a rebuild of the running version" do
    let(:rebuild) { release("1.0.0", rebuild: true, digests: {"app" => "sha256:another"}) }

    it "goes in like any other release, also while a major version waits" do
      plan = plan([rebuild, release("2.0.0")], service: service(majors: :ask))
      expect(plan).to have_attributes(id: rebuild.id, major: false, blocked: nil)
    end

    it "can be skipped without skipping the version" do
      expect(plan([rebuild], care: care(skips: {rebuild.id => "you went back from it"}))).to be_nil
    end
  end
end
