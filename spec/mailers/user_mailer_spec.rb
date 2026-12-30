require "rails_helper"

RSpec.describe UserMailer do
  let(:user) { student }
  let(:session) { class_at(Time.zone.local(2027, 1, 12, 9, 0), name: "Reformer") }
  let(:reservation) { travel_to(session.start_time - 2.days) { Reservation.create!(user: user, class_session: session, class_space: free_space(session)) } }
  let(:sent) { ActionMailer::Base.deliveries }

  before { sent.clear }

  def html(mail) = mail.body.encoded.dup.force_encoding("UTF-8")

  it "la confirmación lleva la fecha en español y los datos del estudio" do
    StudioSetting.create!(StudioSetting::DEFAULTS.merge(phone: "312 000 1122", email: "hola@luum.mx"))
    body = html(described_class.reservation_confirmation(reservation))
    expect(body).to include("12 de enero de 2027", "9:00 a.m.", "312 000 1122", "hola@luum.mx", "© #{Time.current.year}")
    expect(body).not_to match(/luumstudio|January|2024/)
  end

  it "no manda dos veces la misma confirmación" do
    2.times { described_class.reservation_confirmation(reservation).deliver_now }
    expect(sent.size).to eq(1)
    expect(NotificationDelivery.sole).to have_attributes(channel: "email", user: user, status: "sent")
  end

  it "no confirma una reserva que ya se canceló" do
    reservation.cancel!
    described_class.reservation_confirmation(reservation).deliver_now
    expect(sent).to be_empty
    expect(NotificationDelivery.count).to eq(0)
  end

  it "si el correo falla, el reintento sí lo manda" do
    allow_any_instance_of(Mail::TestMailer).to receive(:deliver!).and_raise(Errno::ECONNREFUSED)
    expect { described_class.reservation_confirmation(reservation).deliver_now }.to raise_error(Errno::ECONNREFUSED)

    allow_any_instance_of(Mail::TestMailer).to receive(:deliver!).and_call_original
    described_class.reservation_confirmation(reservation).deliver_now
    expect(sent.size).to eq(1)
  end

  it "cada solicitud de contraseña manda su propio código" do
    2.times do
      user.generate_password_reset_token!
      described_class.password_reset(user).deliver_now
    end
    expect(sent.size).to eq(2)
    expect(html(sent.last)).to include(user.reset_password_token)
    expect(html(sent.last)).not_to include("luumstudio")
  end
end
