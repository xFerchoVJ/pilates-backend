require "rails_helper"

RSpec.describe "Datos del estudio", type: :request do
  let(:public_url) { "/api/v1/public/studio" }
  let(:admin_url) { "/api/v1/admin/studio" }

  def save_as(user, **data)
    patch admin_url, params: { studio: data }, headers: (user ? auth_headers(user) : {}), as: :json
  end

  it "se leen sin iniciar sesión" do
    get public_url
    expect(response).to have_http_status(:ok)
    expect(json_body["phone"]).to eq("+52 312 444 1727")
    expect(json_body).to include("phone_url" => "tel:+523124441727", "whatsapp_url" => nil, "opening_hours" => [], "opening_hours_text" => [])
  end

  it "la administradora los cambia y todos los ven al momento" do
    admin = admin_user
    save_as(admin, phone: "312 000 1122", whatsapp: "312 000 3344", email: "Hola@Luum.mx ")
    expect(response).to have_http_status(:ok)

    get public_url
    expect(json_body).to include("phone" => "312 000 1122", "phone_url" => "tel:+523120001122",
                                 "whatsapp_url" => "https://wa.me/523120003344", "email" => "hola@luum.mx",
                                 "address" => StudioSetting::DEFAULTS[:address])
    expect(StudioSetting.sole.updated_by).to eq(admin)
  end

  it "siempre hay un solo registro" do
    admin = admin_user
    2.times { |index| save_as(admin, phone: "312 000 112#{index}") }
    expect(StudioSetting.sole.phone).to eq("312 000 1121")
    expect { StudioSetting.new(StudioSetting::DEFAULTS).save!(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "solo una administradora puede cambiarlos" do
    save_as(nil, phone: "312 000 1122")
    expect(response).to have_http_status(:unauthorized)
    [ student, create(:user, role: "instructor") ].each do |user|
      save_as(user, phone: "312 000 1122")
      expect(response).to have_http_status(:forbidden)
    end
    expect(StudioSetting.count).to eq(0)
  end

  it "explica en español qué dato está mal y no guarda nada" do
    save_as(admin_user, phone: "123", email: "hola", instagram_url: "javascript:alert(1)", maps_embed_url: "https://otro.com")
    expect(response).to have_http_status(:unprocessable_entity)
    expect(json_body.keys).to contain_exactly("phone", "email", "instagram_url", "maps_embed_url")
    expect(json_body["phone"]).to eq([ "debe tener 10 dígitos" ])
    expect(StudioSetting.count).to eq(0)
  end

  it "acepta el código completo que da Google Maps para insertar el mapa" do
    url = "https://www.google.com/maps/embed?pb=abc"
    save_as(admin_user, maps_embed_url: %(<iframe src="#{url}" width="600"></iframe>))
    expect(json_body["maps_embed_url"]).to eq(url)
  end

  describe "horario" do
    let(:weekdays) { (1..5).map { |day| { day: day, opens: "07:00", closes: "12:00" } } }

    it "junta los días iguales y dice cuáles están cerrados" do
      evenings = (1..5).map { |day| { day: day, opens: "17:00", closes: "21:30" } }
      save_as(admin_user, opening_hours: evenings + weekdays + [ { day: 6, opens: "08:00", closes: "11:00" } ])

      expect(json_body["opening_hours"].first).to eq("day" => 1, "opens" => "07:00", "closes" => "12:00")
      expect(json_body["opening_hours_text"]).to eq([
        { "days" => "Lunes a viernes", "hours" => "7:00 a.m. a 12:00 p.m. y 5:00 p.m. a 9:30 p.m." },
        { "days" => "Sábado", "hours" => "8:00 a.m. a 11:00 a.m." },
        { "days" => "Domingo", "hours" => "Cerrado" }
      ])
    end

    it "dice \"sábado y domingo\" cuando son solo dos días" do
      save_as(admin_user, opening_hours: weekdays)
      expect(json_body["opening_hours_text"].last).to eq("days" => "Sábado y domingo", "hours" => "Cerrado")
    end

    it "se puede dejar vacío" do
      admin = admin_user
      save_as(admin, opening_hours: weekdays)
      save_as(admin, opening_hours: [])
      expect(json_body["opening_hours"]).to eq([])
    end

    it "rechaza horas al revés, encimadas o con formato inválido" do
      admin = admin_user
      [
        [ { day: 1, opens: "12:00", closes: "07:00" } ],
        [ { day: 1, opens: "07:00", closes: "12:00" }, { day: 1, opens: "11:00", closes: "13:00" } ],
        [ { day: 7, opens: "07:00", closes: "12:00" } ],
        [ { day: 1, opens: "25:00", closes: "26:00" } ],
        [ { day: 1, opens: "", closes: "12:00" } ]
      ].each do |hours|
        save_as(admin, opening_hours: hours)
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json_body.keys).to eq([ "opening_hours" ])
      end
    end
  end
end
