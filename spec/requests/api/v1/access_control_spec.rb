require "rails_helper"

# Permisos probados por API: ninguna alumna o instructora debe ver ni cambiar lo que no le toca.
RSpec.describe "Permisos y datos personales", type: :request do
  let(:me) { student }
  let(:other) { student(email: "otra@example.com") }
  let(:admin) { admin_user }
  let(:instructor) { create(:user, role: "instructor") }
  let(:session) { class_at(3.days.from_now) }
  let(:secrets) { %w[password_digest reset_password_token reset_password_sent_at uid] }

  def injury_for(user)
    user.injuries.create!(injury_type: "Rodilla", severity: "leve", recovered: false, date_ocurred: Date.current)
  end

  def reserve(user, class_session = session)
    Reservation.create!(user: user, class_session: class_session, class_space: free_space(class_session))
  end

  describe "credenciales" do
    it "no expone la contraseña ni el código de recuperación en lesiones" do
      other.generate_password_reset_token!
      injury = injury_for(other)

      get "/api/v1/injuries/#{injury.id}", headers: auth_headers(instructor)
      expect(response).to have_http_status(:ok)
      expect(json_body["user"].keys & secrets).to be_empty
      expect(json_body["user"]).to include("id" => other.id, "name" => other.name)

      get "/api/v1/injuries/injuries_by_user", params: { user_id: other.id }, headers: auth_headers(instructor)
      expect(response.body).not_to match(/password_digest|reset_password_token/)
    end

    it "no las expone en transacciones, y conserva los datos que usa el panel" do
      Transaction.create!(user: other, amount: 100, currency: "mxn", transaction_type: "package_purchase",
                          reference: create(:class_package), payment_intent_id: "pi_1")

      get "/api/v1/transactions", headers: auth_headers(admin)
      user = json_body["transactions"].first["user"]
      expect(user.keys & secrets).to be_empty
      expect(user).to include("name", "last_name", "email", "phone")
    end
  end

  describe "reservas" do
    it "una alumna no puede reservar sin pagar con POST /reservations" do
      params = { reservation: { user_id: me.id, class_session_id: session.id, class_space_id: free_space(session).id } }

      expect { post "/api/v1/reservations", params: params, headers: auth_headers(me), as: :json }
        .not_to change(Reservation, :count)
      expect(response).to have_http_status(:forbidden)
    end

    it "una administradora sí puede agregar a mano" do
      params = { reservation: { user_id: me.id, class_session_id: session.id, class_space_id: free_space(session).id } }
      post "/api/v1/reservations", params: params, headers: auth_headers(admin), as: :json

      expect(response).to have_http_status(:created)
      expect(Reservation.last.paid_with).to eq("manual")
    end

    it "una alumna no puede mover su reserva con PATCH" do
      reservation = reserve(me)
      patch "/api/v1/reservations/#{reservation.id}", params: { reservation: { class_space_id: free_space(session).id } },
                                                      headers: auth_headers(me), as: :json
      expect(response).to have_http_status(:forbidden)
    end

    it "al mover una reserva, la administradora libera el lugar anterior y ocupa el nuevo" do
      reservation = reserve(me)
      old_space = reservation.class_space
      new_space = free_space(session)

      patch "/api/v1/reservations/#{reservation.id}", params: { reservation: { class_space_id: new_space.id } },
                                                      headers: auth_headers(admin), as: :json

      expect(response).to have_http_status(:ok)
      expect(old_space.reload).to be_available
      expect(new_space.reload).to be_reserved
    end

    it "cada quien lista solo sus reservas, aunque pida las de otra" do
      mine = reserve(me)
      reserve(other)

      get "/api/v1/reservations", params: { per_page: 100 }, headers: auth_headers(me)
      expect(json_body["reservations"].pluck("id")).to eq([ mine.id ])

      get "/api/v1/reservations", params: { user_id: other.id, per_page: 100 }, headers: auth_headers(me)
      expect(json_body["reservations"]).to be_empty

      get "/api/v1/reservations", params: { per_page: 100 }, headers: auth_headers(admin)
      expect(json_body["reservations"].size).to eq(2)
    end

    it "filtra por fecha sin fallar" do
      reserve(me)
      get "/api/v1/reservations", params: { date_from: Date.current.to_s, date_to: Date.current.to_s }, headers: auth_headers(admin)
      expect(response).to have_http_status(:ok)
      expect(json_body["reservations"].size).to eq(1)
    end
  end

  describe "asistentes de una clase" do
    before do
      injury_for(other)
      reserve(me)
      reserve(other)
    end

    def session_as(user)
      get "/api/v1/class_sessions", params: { per_page: 100 }, headers: auth_headers(user)
      json_body["class_sessions"].find { |item| item["id"] == session.id }
    end

    it "una alumna solo se ve a sí misma, con el total correcto" do
      data = session_as(me)
      expect(data["users_for_class"].pluck("id")).to eq([ me.id ])
      expect(data["users_count_for_class"]).to eq(2)
      expect(response.body).not_to include("otra@example.com")
    end

    it "tampoco los ve en el detalle, en sus reservas ni en la lista de espera" do
      get "/api/v1/class_sessions/#{session.id}", headers: auth_headers(me)
      expect(response.body).not_to include("otra@example.com")

      get "/api/v1/reservations", params: { per_page: 100 }, headers: auth_headers(me)
      expect(json_body["reservations"]).not_to be_empty
      expect(response.body).not_to include("otra@example.com")

      post "/api/v1/class_waitlist_notifications", params: { class_session_id: session.id }, headers: auth_headers(me), as: :json
      expect(response).to have_http_status(:created)
      expect(response.body).not_to include("otra@example.com")
    end

    it "la instructora y la administradora siguen viendo a todas, con sus lesiones" do
      [ instructor, admin ].each do |staff|
        attendee = session_as(staff)["users_for_class"].find { |item| item["id"] == other.id }
        expect(attendee).to include("email" => "otra@example.com")
        expect(attendee["injuries"].size).to eq(1)
      end
    end
  end

  describe "créditos, paquetes, dispositivos y salones" do
    it "cada quien lista solo sus créditos" do
      mine = ClassCredit.create!(user: me, status: "unused")
      ClassCredit.create!(user: other, status: "unused")

      get "/api/v1/class_credits", params: { per_page: 100 }, headers: auth_headers(me)
      expect(json_body["class_credits"].pluck("id")).to eq([ mine.id ])
      get "/api/v1/class_credits", params: { user_id: other.id }, headers: auth_headers(me)
      expect(json_body["class_credits"]).to be_empty
      get "/api/v1/class_credits", params: { user_id: other.id }, headers: auth_headers(admin)
      expect(json_body["class_credits"].size).to eq(1)
    end

    it "no deja ver el paquete de otra alumna" do
      package = give_package(other)
      get "/api/v1/user_class_packages/#{package.id}", headers: auth_headers(me)
      expect(response).to have_http_status(:forbidden)
      get "/api/v1/user_class_packages/#{package.id}", headers: auth_headers(other)
      expect(response).to have_http_status(:ok)
    end

    it "registra el dispositivo siempre a nombre de quien tiene la sesión" do
      post "/api/v1/devices", params: { device: { user_id: other.id, expo_push_token: "abc" } }, headers: auth_headers(me), as: :json
      expect(response).to have_http_status(:created)
      expect(Device.last.user).to eq(me)
    end

    it "solo una administradora puede editar un salón" do
      lounge = session.lounge
      patch "/api/v1/lounges/#{lounge.id}", params: { lounge: { name: "Otro" } }, headers: auth_headers(me), as: :json
      expect(response).to have_http_status(:forbidden)
      expect(lounge.reload.name).not_to eq("Otro")
    end
  end
end
