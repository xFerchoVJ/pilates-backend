require "rails_helper"

RSpec.describe "/api/v1/user_class_packages", type: :routing do
  it "routes to #index" do
    expect(get: "/api/v1/user_class_packages").to route_to("api/v1/user_class_packages#index")
  end

  it "routes to #show" do
    expect(get: "/api/v1/user_class_packages/1").to route_to("api/v1/user_class_packages#show", id: "1")
  end

  it "no expone otras acciones" do
    expect(patch: "/api/v1/user_class_packages/1").not_to be_routable
    expect(delete: "/api/v1/user_class_packages/1").not_to be_routable
  end
end
