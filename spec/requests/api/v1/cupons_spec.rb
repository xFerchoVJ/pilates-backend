require "rails_helper"

RSpec.describe "/api/v1/coupons", type: :request do
  let(:admin) { admin_user }
  let(:attributes) { { code: "BIENVENIDA", discount_type: "percentage", discount_value: 10 } }

  it "una administradora crea, edita y elimina cupones" do
    post "/api/v1/coupons", params: { coupon: attributes }, headers: auth_headers(admin), as: :json
    expect(response).to have_http_status(:created)
    coupon = Coupon.sole

    patch "/api/v1/coupons/#{coupon.id}", params: { coupon: { active: false } }, headers: auth_headers(admin), as: :json
    expect(response).to have_http_status(:ok)
    expect(coupon.reload.active).to be(false)

    delete "/api/v1/coupons/#{coupon.id}", headers: auth_headers(admin)
    expect(response).to have_http_status(:no_content)
    expect(Coupon.count).to eq(0)
  end

  it "rechaza un cupón sin código" do
    post "/api/v1/coupons", params: { coupon: attributes.except(:code) }, headers: auth_headers(admin), as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it "un cupón recién creado con límite total se puede usar" do
    create(:coupon, code: "LIMITE", active: true, usage_limit: 5, times_used: nil, only_new_users: false,
                    starts_at: 1.day.ago, ends_at: 1.day.from_now)
    result = Coupons::ValidateAndApplyService.new(coupon_code: "limite", price_cents: 10_000, user: student).call
    expect(result[:success]).to be(true)
  end

  it "una alumna o instructora no puede administrarlos" do
    [ student, create(:user, role: "instructor") ].each do |user|
      post "/api/v1/coupons", params: { coupon: attributes }, headers: auth_headers(user), as: :json
      expect(response).to have_http_status(:forbidden)
      get "/api/v1/coupons", headers: auth_headers(user)
      expect(response).to have_http_status(:forbidden)
    end
    expect(Coupon.count).to eq(0)
  end
end
