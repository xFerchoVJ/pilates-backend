require "rails_helper"

RSpec.describe NotificateClassSessionJob do
  let(:nine) { Time.zone.local(2027, 1, 12, 9, 0) }
  let(:user) { student }
  let(:session) { class_at(nine, name: "Reformer") }

  def reserve(person = user, class_session = session)
    Reservation.create!(user: person, class_session: class_session, class_space: free_space(class_session), paid_with: "manual")
  end

  def run_at(hour, minute) = travel_to(nine.change(hour: hour, min: minute)) { described_class.new.perform }

  before do
    travel_to(nine - 2.days) do
      phone_for(user)
      reserve
    end
  end

  it "avisa una sola vez, con la hora de la clase, aunque el job corra varias veces" do
    [ [ 7, 50 ], [ 8, 0 ], [ 8, 10 ], [ 8, 20 ] ].each { |time| run_at(*time) }
    expect(expo.bodies).to eq([ "Tu clase Reformer comienza a las 9:00 a.m." ])
    expect(expo.messages.sole["data"]).to include("type" => "class_reminder", "class_session_id" => session.id)
  end

  it "escribe bien la una de la tarde" do
    session.update!(start_time: nine + 4.hours, end_time: nine + 5.hours)
    run_at(12, 0)
    expect(expo.bodies).to eq([ "Tu clase Reformer comienza a la 1:00 p.m." ])
  end

  it "no depende de que el job corra justo a tiempo" do
    run_at(8, 25)
    expect(expo.bodies.size).to eq(1)
  end

  it "manda la hora nueva si la clase cambió de horario" do
    run_at(7, 50)
    session.update!(start_time: nine + 15.minutes, end_time: nine + 75.minutes)
    run_at(8, 20)
    expect(expo.bodies).to eq([ "Tu clase Reformer comienza a las 9:15 a.m." ])
  end

  it "vuelve a avisar si la clase se movió después del recordatorio" do
    run_at(8, 0)
    session.update!(start_time: nine + 3.hours, end_time: nine + 4.hours)
    run_at(8, 10)
    run_at(11, 0)
    expect(expo.bodies.last).to end_with("12:00 p.m.")
    expect(expo.bodies.size).to eq(2)
  end

  it "no avisa de una clase cerrada ni a quien canceló" do
    other = student
    phone_for(other)
    travel_to(nine - 1.day) { reserve(other).cancel! }
    run_at(8, 0)
    expect(expo.messages.size).to eq(1)

    closed = travel_to(nine - 2.days) { class_at(nine).tap { |item| reserve(other, item) } }
    closed.soft_delete!
    run_at(8, 10)
    expect(expo.messages.size).to eq(1)
  end

  it "no le recuerda la clase a quien acaba de reservarla" do
    newcomer = student
    phone_for(newcomer)
    travel_to(nine - 45.minutes) { reserve(newcomer) }
    run_at(8, 20)
    expect(expo.tokens).not_to include("ExponentPushToken[token-#{newcomer.id}]")
  end

  it "si Expo no responde, lo intenta en la siguiente corrida y llega una vez" do
    expo.fail_next(return_code: :couldnt_connect)
    3.times { |index| run_at(8, index * 10) }
    expect(expo.messages.size).to eq(1)
  end

  it "si Expo está saturado o caído, también lo reintenta" do
    expo.fail_next(return_code: :ok, code: 503)
    expo.fail_next(return_code: :ok, code: 429)
    3.times { |index| run_at(8, index * 10) }
    expect(expo.messages.size).to eq(1)
  end

  # Quizá Expo sí lo recibió: repetirlo podría duplicarlo.
  it "si la conexión se corta a la mitad, no arriesga un segundo aviso" do
    expo.fail_next(return_code: :operation_timedout, connect_time: 0.2)
    2.times { |index| run_at(8, index * 10) }
    expect(expo.messages).to be_empty
    expect(NotificationDelivery.sole).to be_failed
  end

  it "un fallo con una alumna no deja sin aviso a las demás" do
    other = student
    phone_for(other)
    travel_to(nine - 1.day) { reserve(other) }
    expo.fail_next(return_code: :couldnt_connect)
    run_at(8, 0)
    expect(expo.messages.size).to eq(1)
  end

  it "da de baja el teléfono que ya no existe y avisa a los demás de esa alumna" do
    phone_for(user, token: "viejo")
    expo.reject_token("viejo")
    run_at(8, 0)
    expect(user.devices.pluck(:expo_push_token)).to eq([ "token-#{user.id}" ])
    expect(NotificationDelivery.sole).to be_sent
  end
end
