require "rails_helper"

RSpec.describe "/api/v1/devices", type: :routing do
  it "routes to #index" do
    expect(get: "/api/v1/devices").to route_to("api/v1/devices#index")
  end

  it "routes to #show" do
    expect(get: "/api/v1/devices/1").to route_to("api/v1/devices#show", id: "1")
  end

  it "routes to #create" do
    expect(post: "/api/v1/devices").to route_to("api/v1/devices#create")
  end

  it "routes to #update" do
    expect(patch: "/api/v1/devices/1").to route_to("api/v1/devices#update", id: "1")
    expect(put: "/api/v1/devices/1").to route_to("api/v1/devices#update", id: "1")
  end

  it "routes to #destroy" do
    expect(delete: "/api/v1/devices/1").to route_to("api/v1/devices#destroy", id: "1")
  end
end
