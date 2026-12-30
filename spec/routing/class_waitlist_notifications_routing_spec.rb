require "rails_helper"

RSpec.describe "/api/v1/class_waitlist_notifications", type: :routing do
  it "routes to #create" do
    expect(post: "/api/v1/class_waitlist_notifications").to route_to("api/v1/class_waitlist_notifications#create")
  end

  it "routes to #destroy" do
    expect(delete: "/api/v1/class_waitlist_notifications/1").to route_to("api/v1/class_waitlist_notifications#destroy", id: "1")
  end

  it "no expone otras acciones" do
    expect(get: "/api/v1/class_waitlist_notifications").not_to be_routable
    expect(get: "/api/v1/class_waitlist_notifications/1").not_to be_routable
    expect(patch: "/api/v1/class_waitlist_notifications/1").not_to be_routable
  end
end
