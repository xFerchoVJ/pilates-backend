require "rails_helper"

# Nada del historial se borra: se archiva o cambia de estado.
RSpec.describe "Conservar el historial", type: :request do
  let(:admin) { admin_user }
  let(:user) { student }
  let(:session) { class_at(3.days.from_now) }

  describe "eliminar un paquete del catálogo" do
    let!(:package) { give_package(user) }
    let(:class_package) { package.class_package }

    before { delete "/api/v1/class_packages/#{class_package.id}", headers: auth_headers(admin) }

    it "conserva lo que ya compraron las alumnas y permite usarlo" do
      expect(response).to have_http_status(:no_content)
      expect(package.reload.remaining_classes).to eq(5)
      expect(book(user, session)[:success]).to be(true)
    end

    it "deja de mostrarse y de venderse" do
      [ admin, user ].each do |viewer|
        get "/api/v1/class_packages", params: { per_page: 100 }, headers: auth_headers(viewer)
        expect(json_body["class_packages"]).to be_empty
      end

      expect(Stripe::PaymentIntent).not_to receive(:create)
      post "/api/v1/class_packages/purchase_with_payment", params: { class_package_id: class_package.id }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it "no vende un paquete desactivado ni uno que no existe" do
    inactive = create(:class_package, status: false, unlimited: false)
    expect(Stripe::PaymentIntent).not_to receive(:create)

    [ inactive.id, 0 ].each do |id|
      post "/api/v1/class_packages/purchase_with_payment", params: { class_package_id: id }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(json_body["error"]).to eq("El paquete de clase no fue encontrado")
    end
  end

  describe "eliminar un salón o su diseño" do
    before { Reservation.create!(user: user, class_session: session, class_space: free_space(session)) }

    it "conserva clases y reservas, y deja de listar el salón" do
      delete "/api/v1/lounges/#{session.lounge_id}", headers: auth_headers(admin)
      expect(response).to have_http_status(:no_content)
      expect([ ClassSession.count, Reservation.count ]).to eq([ 1, 1 ])

      get "/api/v1/lounges", params: { per_page: 100 }, headers: auth_headers(admin)
      expect(json_body["lounges"]).to be_empty
    end

    it "conserva los salones que usan el diseño, y deja de listarlo" do
      delete "/api/v1/lounges_designs/#{session.lounge.lounge_design_id}", headers: auth_headers(admin)
      expect(response).to have_http_status(:no_content)
      expect([ Lounge.count, ClassSession.count, Reservation.count ]).to eq([ 1, 1, 1 ])

      get "/api/v1/lounges_designs", headers: auth_headers(admin)
      expect(json_body).to be_empty
    end
  end

  describe "cancelar una reserva" do
    before do
      give_package(user)
      book(user, session)
      @reservation = user.reservations.sole
      2.times { delete "/api/v1/reservations/#{@reservation.id}", headers: auth_headers(user) }
    end

    it "responde bien al doble toque y solo devuelve una clase" do
      expect(response).to have_http_status(:ok)
      expect(user.user_class_packages.sole.remaining_classes).to eq(5)
      expect(@reservation.reload.cancelled_by_id).to eq(user.id)
    end

    it "la app ya instalada deja de verla, igual que antes" do
      get "/api/v1/reservations", params: { user_id: user.id, per_page: 100 }, headers: auth_headers(user)
      expect(json_body["reservations"]).to be_empty

      get "/api/v1/me", headers: auth_headers(user)
      expect(json_body["next_reservation"]).to be_nil
      expect(json_body["reservations"]).to be_empty

      get "/api/v1/class_sessions", headers: auth_headers(admin)
      expect(json_body["class_sessions"].first).to include("users_count_for_class" => 0, "users_for_class" => [], "spots_left" => session.class_spaces.count)
    end

    it "el panel puede pedir también las canceladas" do
      get "/api/v1/reservations", params: { include_cancelled: true }, headers: auth_headers(admin)
      expect(json_body["reservations"].sole).to include("id" => @reservation.id, "status" => false)
    end
  end

  describe "respuestas acotadas aunque el historial crezca" do
    it "lista primero las reservas más nuevas" do
      old = Reservation.create!(user: user, class_session: session, class_space: free_space(session), created_at: 2.months.ago)
      other_session = class_at(4.days.from_now)
      recent = Reservation.create!(user: user, class_session: other_session, class_space: free_space(other_session))

      get "/api/v1/reservations", params: { per_page: 100 }, headers: auth_headers(user)
      expect(json_body["reservations"].pluck("id")).to eq([ recent.id, old.id ])
    end

    it "la sesión y los salones no arrastran todo el historial" do
      old_session = class_at(2.months.ago, lounge: session.lounge)
      Reservation.create!(user: user, class_session: old_session, class_space: free_space(old_session))
      upcoming = Reservation.create!(user: user, class_session: session, class_space: free_space(session))

      get "/api/v1/me", headers: auth_headers(user)
      expect(json_body["reservations"].pluck("id")).to eq([ upcoming.id ])

      get "/api/v1/lounges", params: { per_page: 100 }, headers: auth_headers(admin)
      expect(json_body["lounges"].sole["class_sessions"].pluck("id")).to eq([ session.id ])
    end

    %w[class_sessions reservations users].each do |resource|
      it "listar más #{resource} no multiplica las consultas" do
        count_queries = lambda do
          total = 0
          counter = ->(*, payload) { total += 1 unless payload[:name].to_s.match?(/SCHEMA|TRANSACTION/) }
          ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
            get "/api/v1/#{resource}", params: { per_page: 100 }, headers: auth_headers(admin)
          end
          expect(response).to have_http_status(:ok)
          total
        end
        add_class = lambda do |days|
          item = class_at(days.days.from_now, instructor: create(:user, role: "instructor"), lounge: session.lounge)
          2.times do
            attendee = student
            give_package(attendee)
            Reservation.create!(user: attendee, class_session: item, class_space: free_space(item))
          end
        end

        add_class.call(5)
        count_queries.call
        few = count_queries.call
        (6..11).each { |days| add_class.call(days) }
        expect(count_queries.call).to eq(few)
      end
    end
  end
end
