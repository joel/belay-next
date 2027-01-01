# frozen_string_literal: true

RSpec.describe Belay::Domain::CaseFile do
  def case_file(**more) = described_class.new(title: "Wiki", from: "1.0", to: "2.0", updates: ["app"], **more)

  it "keeps names and drops values, whoever fills it in" do
    file = case_file(variables: {"app" => {"SMTP_HOST" => "mail"}, "db" => ["PASSWORD=hunter2"]}, commands: {"migrate" => ["app", "--key", "x"]})
    expect(file).to have_attributes(variables: {"app" => ["SMTP_HOST"], "db" => ["PASSWORD"]}, commands: ["migrate"])
  end

  it "tells the story in the order in which it happened" do
    expect(case_file(releases: [release("2.0"), release("1.10"), release("1.9")]).releases.map(&:id)).to eq %w[1.9 1.10 2.0]
  end
end
