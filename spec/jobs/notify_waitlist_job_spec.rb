require "rails_helper"

RSpec.describe NotifyWaitlistJob do
  let(:session) { class_at(2.days.from_now.change(hour: 9), name: "Reformer") }
  let(:waiting) { student.tap { |user| phone_for(user) } }
  let!(:entry) { ClassWaitlistNotification.create!(class_session: session, user: waiting) }

  def reserve(user = student)
    Reservation.create!(user: user, class_session: session, class_space: free_space(session), paid_with: "manual")
  end

  it "cancelar una reserva lo encola, sin hablar con Expo en la misma petición" do
    reservation = reserve
    expect(described_class).to receive(:perform_async).with(session.id).once
    reservation.cancel!
    expect(expo.messages).to be_empty
  end

  it "avisa una sola vez aunque el mismo aviso se procese dos veces" do
    2.times { described_class.new.perform(session.id) }
    entry.update!(notified_at: nil)
    described_class.new.perform(session.id)
    expect(expo.bodies).to eq([ "Hay un lugar disponible en Reformer, el #{I18n.l(session.start_time.to_date, format: :short_day, locale: :es)} a las #{I18n.l(session.start_time, format: :clock, locale: :es)} ¡Reserva antes de que se acabe!" ])
  end

  it "descarta el aviso si el lugar ya se ocupó o la clase se cerró" do
    taken = session.class_spaces.map { |space| Reservation.create!(user: student, class_session: session, class_space: space, paid_with: "manual") }
    described_class.new.perform(session.id)
    expect(expo.messages).to be_empty

    allow(described_class).to receive(:perform_async)
    taken.first.cancel!
    session.soft_delete!
    described_class.new.perform(session.id)
    expect(expo.messages).to be_empty
    expect(entry.reload.notified_at).to be_nil
  end

  it "no le avisa a quien ya tiene lugar en la clase" do
    reserve(waiting)
    described_class.new.perform(session.id)
    expect(expo.messages).to be_empty
  end

  it "si Expo no responde falla para reintentarse, sin repetir a quien ya recibió" do
    other = student.tap { |user| phone_for(user) }
    ClassWaitlistNotification.create!(class_session: session, user: other)
    expo.fail_next(return_code: :couldnt_connect)

    expect { described_class.new.perform(session.id) }.to raise_error(Notifications::ExpoClient::NotSentError)
    described_class.new.perform(session.id)
    expect(expo.tokens).to contain_exactly("ExponentPushToken[token-#{other.id}]", "ExponentPushToken[token-#{waiting.id}]")
  end
end
