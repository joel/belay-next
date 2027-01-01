# frozen_string_literal: true

RSpec.describe "A service on the network of the server", :docker do
  it "is rehearsed beside the real one, on the same port" do
    a_new_service(world.layouts.host_network)
    expect(adopt).to have_ended "ok"
    publish "1.3.0", that: :migrates
    expect(update(to: "1.3.0")).to have_ended "ok"
    expect(project).to runs("1.3.0")
    expect(world.leftovers).to be_empty
  end
end
