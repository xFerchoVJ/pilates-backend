require "rails_helper"

RSpec.describe "/api/v1/class_waitlist_notifications", type: :request do
  let(:me) { student }
  let(:session) { class_at(2.days.from_now) }

  it "anota a la alumna una sola vez y le permite salirse" do
    2.times do
      post "/api/v1/class_waitlist_notifications", params: { class_session_id: session.id }, headers: auth_headers(me), as: :json
      expect(response).to have_http_status(:created)
    end
    entry = me.class_waitlist_notifications.sole

    delete "/api/v1/class_waitlist_notifications/#{entry.id}", params: { class_session_id: session.id }, headers: auth_headers(me)
    expect(response).to have_http_status(:no_content)
    expect(me.class_waitlist_notifications.reload).to be_empty
  end

  it "pide iniciar sesión" do
    post "/api/v1/class_waitlist_notifications", params: { class_session_id: session.id }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
