require "rails_helper"

RSpec.describe "/api/v1/devices", type: :request do
  let(:me) { student }

  def register(user, token)
    post "/api/v1/devices", params: { device: { expo_push_token: token } }, headers: auth_headers(user), as: :json
  end

  it "registra, actualiza y quita un dispositivo propio" do
    register(me, "token-1")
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
    register(me, "")
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it "registrar otra vez el mismo teléfono no lo duplica ni falla" do
    2.times { register(me, "token-1") }
    expect(response).to have_http_status(:created)
    expect(json_body["id"]).to eq(me.devices.sole.id)
  end

  it "reconoce el mismo teléfono con los dos formatos que ha mandado la app" do
    register(me, "ExponentPushToken[token-1]")
    register(me, "token-1")
    expect(me.devices.sole.expo_push_token).to eq("token-1")
  end

  it "si otra cuenta entra en el mismo teléfono, la anterior deja de recibir ahí" do
    other = student
    Device.insert!({ user_id: other.id, expo_push_token: "ExponentPushToken[token-1]", created_at: 1.year.ago, updated_at: 1.year.ago })
    register(me, "token-1")
    expect(other.devices).to be_empty
    expect(me.devices.count).to eq(1)
  end

  describe "al cerrar sesión" do
    let(:session) do
      post "/api/v1/login", params: { email: me.email, password: me.password }, as: :json
      json_body
    end
    let(:headers) { { "Authorization" => "Bearer #{session['access_token']}" } }
    let!(:phone) { phone_for(me) }
    let!(:tablet) { phone_for(me, token: "tablet") }

    it "desvincula solo ese teléfono" do
      post "/api/v1/logout", params: { refresh_token: session["refresh_token"], device_id: phone.id }, headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(me.devices).to eq([ tablet ])
    end

    it "también si el token de acceso ya venció" do
      post "/api/v1/logout", params: { refresh_token: session["refresh_token"], device_id: phone.id }, as: :json
      expect(me.devices).to eq([ tablet ])
    end

    it "no desvincula el teléfono de otra persona" do
      theirs = phone_for(student)
      post "/api/v1/logout", params: { refresh_token: session["refresh_token"], device_id: theirs.id }, headers: headers, as: :json
      expect(Device.exists?(theirs.id)).to be(true)
    end

    it "la versión instalada de la app, que no manda el teléfono, sigue funcionando" do
      post "/api/v1/logout", params: { refresh_token: session["refresh_token"] }, headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(me.devices.count).to eq(2)
    end

    it "al cerrar todas las sesiones, desvincula todos" do
      post "/api/v1/logout_all", headers: headers
      expect(me.devices.reload).to be_empty
    end
  end
end
