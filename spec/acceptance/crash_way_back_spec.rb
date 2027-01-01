# frozen_string_literal: true

RSpec.describe "The engine dies on the way back", :docker do
  def die_on_the_way_back(moment) = die(moment, during: "1.1.0") { publish "1.1.0", that: :fails_for_real }

  it "after the data was put back, before `returned`: the old version is back with its data" do
    die_on_the_way_back :restored
    expect_recovery "1.0.0"
  end

  it "after `returned`: the old version is back with its data" do
    die_on_the_way_back :returned
    expect_recovery "1.0.0"
  end

  it "after the old version was started again: what was written since is kept" do
    die_on_the_way_back :started_again
    project.add_note
    expect_recovery "1.0.0", notes: 4
  end
end
