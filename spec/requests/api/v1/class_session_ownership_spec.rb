require "rails_helper"

RSpec.describe "Quién puede editar una clase", type: :request do
  let(:owner) { create(:user, role: "instructor") }
  let(:session) { class_at(2.days.from_now, instructor: owner) }

  def rename(user)
    patch "/api/v1/class_sessions/#{session.id}", params: { class_session: { name: "Nuevo" } }, headers: auth_headers(user), as: :json
  end

  def remove(user) = delete("/api/v1/class_sessions/#{session.id}", headers: auth_headers(user))

  it "una instructora edita y elimina las suyas" do
    rename(owner)
    expect(response).to have_http_status(:ok)
    remove(owner)
    expect(response).to have_http_status(:no_content)
    expect(session.reload).to have_attributes(name: "Nuevo", closed_reason: "studio", closed_by_id: owner.id)
  end

  it "una instructora no toca las de otra, ni una alumna ninguna" do
    [ create(:user, role: "instructor"), student ].each do |user|
      rename(user)
      expect(response).to have_http_status(:forbidden)
      remove(user)
      expect(response).to have_http_status(:forbidden)
    end
    expect(session.reload.deleted_at).to be_nil
    expect(session.name).not_to eq("Nuevo")
  end

  it "la administradora edita y elimina todas" do
    admin = admin_user
    rename(admin)
    expect(response).to have_http_status(:ok)
    remove(admin)
    expect(session.reload.closed_by).to eq(admin)
  end

  it "el panel distingue una clase cerrada de una abierta" do
    empty = class_at(40.minutes.from_now)
    CleanupPastClassSessionsJob.new.perform
    remove(admin_user)
    open = class_at(3.days.from_now)

    get "/api/v1/class_sessions", params: { per_page: 100 }, headers: auth_headers(admin_user)
    states = json_body["class_sessions"].to_h { |item| [ item["id"], item.values_at("closed", "closed_reason") ] }
    expect(states).to include(empty.id => [ true, "empty" ], session.id => [ true, "studio" ], open.id => [ false, nil ])
  end
end
