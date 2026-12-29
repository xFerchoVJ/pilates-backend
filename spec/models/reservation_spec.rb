require "rails_helper"

RSpec.describe Reservation, type: :model do
  let(:push_service) { instance_double(Notifications::PushNotificationsService, call: { success: true }) }
  let(:waitlisted) { create(:user, role: "user") }

  before do
    allow(Notifications::PushNotificationsService).to receive(:new).and_return(push_service)
    waitlisted.devices.create!(expo_push_token: "ExponentPushToken[test]")
  end

  def reserve(session)
    described_class.create!(
      user: create(:user, role: "user"),
      class_session: session,
      class_space: session.class_spaces.first
    )
  end

  describe "al cancelar (destroy)" do
    it "libera el espacio y avisa a la lista de espera en clases futuras" do
      session = create(:class_session, start_time: 1.day.from_now, end_time: 1.day.from_now + 1.hour)
      reservation = reserve(session)
      entry = ClassWaitlistNotification.create!(class_session: session, user: waitlisted)

      reservation.destroy!

      expect(reservation.class_space.reload).to be_available
      expect(Notifications::PushNotificationsService).to have_received(:new).once
      expect(entry.reload.notified_at).to be_present
    end

    it "cancela sin error y avisa al resto de la lista si falla un push" do
      session = create(:class_session, start_time: 1.day.from_now, end_time: 1.day.from_now + 1.hour)
      reservation = reserve(session)
      other = create(:user, role: "user")
      other.devices.create!(expo_push_token: "ExponentPushToken[other]")
      failed_entry = ClassWaitlistNotification.create!(class_session: session, user: waitlisted)
      notified_entry = ClassWaitlistNotification.create!(class_session: session, user: other)

      calls = 0
      allow(push_service).to receive(:call) do
        calls += 1
        raise Exponent::Push::UnknownError, "Expo 500" if calls == 1

        { success: true }
      end

      expect { Reservations::CancelService.new(reservation: reservation).call }.not_to raise_error

      expect(described_class.exists?(reservation.id)).to be(false)
      expect(failed_entry.reload.notified_at).to be_nil
      expect(notified_entry.reload.notified_at).to be_present
    end

    it "no avisa a la lista de espera si la clase ya empezó" do
      session = create(:class_session, start_time: 1.hour.ago, end_time: 1.hour.from_now)
      reservation = reserve(session)
      ClassWaitlistNotification.create!(class_session: session, user: waitlisted)

      reservation.destroy!

      expect(Notifications::PushNotificationsService).not_to have_received(:new)
    end
  end
end
