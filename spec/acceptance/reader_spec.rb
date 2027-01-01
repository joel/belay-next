# frozen_string_literal: true

RSpec.describe "A major version with a reader of release notes", :docker do
  rename = {kind: "rename_env", service: "app", name: "GREETING", to: "WELCOME", why: "It was renamed in 2.0."}
  notes = {"2.0.0" => "GREETING is now called WELCOME."}

  it "moves a variable, with its value, when the owner agrees" do
    an_adopted_service(reader: a_reader_that_says(:go, steps: [rename]), notes:)
    publish "2.0.0", that: :needs_welcome
    look
    expect(offer).to include("major" => true, "opinion" => a_hash_including("decision" => "go"))
    expect(update(to: "2.0.0")).to have_ended "ok"
    expect(project).to runs("2.0.0")
    expect(project.container("app").env).to include("WELCOME" => "he$llo").and(satisfy { !it.key?("GREETING") })
  end

  # Compose takes a variable away with !reset only when the file has the variables as a map.
  {variables_in_a_list: "he$llo", variables_in_a_file: "hello"}.each do |layout, greeting|
    it "installs exactly what was rehearsed, or nothing, with #{layout.to_s.tr("_", " ")}" do
      an_adopted_service(layout, reader: a_reader_that_says(:go, steps: [rename]), notes:)
      publish "2.0.0", that: :needs_welcome
      look
      expect(offer).to include("opinion" => a_hash_including("decision" => "go"))
      before = project.containers
      run = try_update(to: "2.0.0")
      if run["status"] == "ok"
        expect(project).to runs("2.0.0", greeting:)
        expect(project.container("app").env).not_to include("GREETING")
      else
        unless_weak("F4") { expect(project.containers).to eq before }
      end
    end
  end

  it "waits for the owner when the reader advises against it" do
    a_new_service(reader: a_reader_that_says(:hold), notes:)
    publish "2.0.0"
    look
    expect(offer).to include("release" => "2.0.0", "slot" => nil, "opinion" => a_hash_including("decision" => "hold"))
  end

  it "does not go in by itself when a step would change which code runs" do
    step = {kind: "set_env", service: "app", name: "LD_PRELOAD", value: "/data/evil.so", why: "The notes say so."}
    an_adopted_service(reader: a_reader_that_says(:go, steps: [step]), notes:)
    publish "2.0.0"
    look
    expect(belay.service(:notes)).to include("status" => "waiting", "next" => a_hash_including("slot" => nil))
  end
end
