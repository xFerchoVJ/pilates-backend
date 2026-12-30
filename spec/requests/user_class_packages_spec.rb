require "rails_helper"

RSpec.describe "/api/v1/user_class_packages", type: :request do
  let(:me) { student }

  it "cada alumna ve solo sus paquetes" do
    mine = give_package(me)
    other = give_package(student)

    get "/api/v1/user_class_packages", headers: auth_headers(me)
    expect(json_body["user_class_packages"].pluck("id")).to eq([ mine.id ])

    get "/api/v1/user_class_packages/#{mine.id}", headers: auth_headers(me)
    expect(response).to have_http_status(:ok)

    get "/api/v1/user_class_packages/#{other.id}", headers: auth_headers(me)
    expect(response).to have_http_status(:forbidden)
  end
end
