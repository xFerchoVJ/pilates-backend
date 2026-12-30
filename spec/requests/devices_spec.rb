require "rails_helper"

RSpec.describe "/api/v1/devices", type: :request do
  let(:me) { student }

  it "registra, actualiza y quita un dispositivo propio" do
    post "/api/v1/devices", params: { device: { expo_push_token: "token-1" } }, headers: auth_headers(me), as: :json
    expect(response).to have_http_status(:created)
    device = me.devices.sole

    patch "/api/v1/devices/#{device.id}", params: { device: { expo_push_token: "token-2" } }, headers: auth_headers(me), as: :json
    expect(response).to have_http_status(:ok)
    expect(device.reload.expo_push_token).to eq("token-2")

    delete "/api/v1/devices/#{device.id}", headers: auth_headers(me)
    expect(response).to have_http_status(:no_content)
    expect(me.devices).to be_empty
  end

  it "exige el token del dispositivo" do
    post "/api/v1/devices", params: { device: { expo_push_token: "" } }, headers: auth_headers(me), as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end
end
