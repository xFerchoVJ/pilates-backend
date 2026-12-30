require "rails_helper"

RSpec.describe CheckPushReceiptsJob do
  let(:user) { student }
  let!(:device) { phone_for(user) }

  def send_push
    Notifications::PushNotificationsService.new(user: user, event_key: "prueba", title: "Hola", body: "Prueba").call
  end

  it "espera 15 minutos y consulta cada recibo una sola vez" do
    send_push
    described_class.new.perform
    expect(expo.receipt_requests).to be_empty

    travel(16.minutes) { 2.times { described_class.new.perform } }
    expect(expo.receipt_requests).to eq([ [ "ticket-1" ] ])
  end

  it "da de baja el teléfono que Apple o Google reportan como desinstalado" do
    send_push
    expo.receipt_errors["ticket-1"] = "DeviceNotRegistered"
    travel(16.minutes) { described_class.new.perform }
    expect(user.devices.reload).to be_empty
    expect(NotificationDelivery.sole).to have_attributes(status: "failed", error: "DeviceNotRegistered")
  end

  it "no da de baja un teléfono que se volvió a registrar después del envío" do
    send_push
    expo.receipt_errors["ticket-1"] = "DeviceNotRegistered"
    travel(5.minutes) { Device.register!(user: user, token: device.expo_push_token) }
    travel(16.minutes) { described_class.new.perform }
    expect(user.devices.count).to eq(1)
  end

  it "si Expo no responde, vuelve a consultar en la siguiente corrida" do
    send_push
    expo.fail_next(return_code: :couldnt_connect)
    travel(16.minutes) { 2.times { described_class.new.perform } }
    expect(expo.receipt_requests.size).to eq(1)
  end
end
