require "rails_helper"

RSpec.describe "Eliminar cuenta", type: :request do
  let(:user) { create(:user, role: "user", email: "ana@example.com", name: "Ana", last_name: "Prueba", phone: "3120000000", password: "secreta1") }
  let(:package) { give_package(user) }
  let!(:sale) do
    Transaction.create!(user: user, amount: 50_000, currency: "mxn", transaction_type: "package_purchase", status: "succeeded",
                        reference: package.class_package, payment_intent_id: "pi_venta")
  end

  def delete_account(as: user)
    delete "/api/v1/users/#{user.id}", headers: auth_headers(as)
  end

  it "borra los datos personales y conserva ventas, paquetes y asistencias" do
    user.injuries.create!(injury_type: "Rodilla", severity: "leve", recovered: false, date_ocurred: Date.current)
    user.devices.create!(expo_push_token: "abc")
    past = class_at(2.days.ago)
    Reservation.create!(user: user, class_session: past, class_space: free_space(past))
    CleanupPastClassSessionsJob.new.perform

    delete_account
    expect(response).to have_http_status(:ok)
    expect(json_body["success"]).to be(true)

    expect(user.reload.attributes.values_at("phone", "birthdate", "uid", "password_digest", "gender").compact_blank).to be_empty
    expect(user.attributes.to_s).not_to match(/ana@example|Prueba|3120000000/)
    expect(user.deleted_at).to be_present
    expect([ user.injuries.count, user.devices.count ]).to eq([ 0, 0 ])

    expect(sale.reload).to have_attributes(user_id: user.id, amount: 50_000, payment_intent_id: "pi_venta")
    expect(user.user_class_packages.count).to eq(1)
    expect(user.class_attendances.count).to eq(1)
    expect(user.reservations.active.count).to eq(1)
  end

  it "cancela sus reservas futuras y libera los lugares" do
    session = class_at(2.days.from_now)
    space = free_space(session)
    package
    book(user, session, space: space)

    delete_account
    expect(user.reservations.active).to be_empty
    expect(space.reload).to be_available
  end

  it "limpia el correo guardado en movimientos anteriores" do
    old = Transaction.create!(user: user, amount: 0, currency: "mxn", transaction_type: "class_redeemed", status: "succeeded",
                              reference: package, payment_intent_id: "ana@example.com-1-1700000000")
    delete_account
    expect(old.reload.payment_intent_id).not_to include("ana@example.com")
  end

  it "funciona para quien usó un cupón, y conserva ese uso" do
    coupon = Coupon.create!(code: "HOLA", discount_type: "percentage", discount_value: "10")
    CouponUsage.create!(coupon: coupon, user: user, payment_transaction: sale)
    delete_account
    expect(response).to have_http_status(:ok)
    expect(CouponUsage.count).to eq(1)
  end

  it "ya no puede entrar, y su sesión abierta deja de servir" do
    headers = auth_headers(user)
    post "/api/v1/login", params: { email: "ana@example.com", password: "secreta1" }, as: :json
    refresh_token = json_body["refresh_token"]

    delete "/api/v1/users/#{user.id}", headers: headers

    get "/api/v1/me", headers: headers
    expect(response).to have_http_status(:unauthorized)
    post "/api/v1/login", params: { email: "ana@example.com", password: "secreta1" }, as: :json
    expect(response).to have_http_status(:unauthorized)
    post "/api/v1/refresh", params: { refresh_token: refresh_token }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it "puede volver a registrarse con el mismo correo" do
    delete_account
    post "/api/v1/signup", params: { user: { email: "ana@example.com", password: "secreta2", name: "Ana", last_name: "Nueva", phone: "3121111111" } }, as: :json
    expect(response).to have_http_status(:created)
  end

  it "deja de aparecer en la lista de usuarias del panel" do
    admin = admin_user
    delete_account(as: admin)
    get "/api/v1/users", params: { per_page: 100 }, headers: auth_headers(admin)
    expect(json_body["users"].pluck("id")).to eq([ admin.id ])
  end

  it "no elimina a una instructora con clases por dar" do
    instructor = create(:user, role: "instructor")
    class_at(2.days.from_now, instructor: instructor)
    delete "/api/v1/users/#{instructor.id}", headers: auth_headers(admin_user)
    expect(response).to have_http_status(:unprocessable_entity)
    expect(instructor.reload.deleted_at).to be_nil
  end

  it "una alumna no puede eliminar la cuenta de otra" do
    delete_account(as: student)
    expect(response).to have_http_status(:forbidden)
  end
end
