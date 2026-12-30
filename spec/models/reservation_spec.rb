require "rails_helper"

RSpec.describe Reservation, type: :model do
  def reserve(session)
    described_class.create!(
      user: create(:user, role: "user"),
      class_session: session,
      class_space: session.class_spaces.first
    )
  end

  describe "al cancelar" do
    it "libera el espacio y avisa a la lista de espera en clases futuras" do
      session = create(:class_session, start_time: 1.day.from_now, end_time: 1.day.from_now + 1.hour)
      reservation = reserve(session)
      expect(NotifyWaitlistJob).to receive(:perform_async).with(session.id).once

      reservation.cancel!
      expect(reservation.class_space.reload).to be_available
    end

    it "cancela sin error aunque no se pueda encolar el aviso" do
      session = create(:class_session, start_time: 1.day.from_now, end_time: 1.day.from_now + 1.hour)
      reservation = reserve(session)
      allow(NotifyWaitlistJob).to receive(:perform_async).and_raise("Redis no responde")

      expect { Reservations::CancelService.new(reservation: reservation).call }.not_to raise_error
      expect(reservation.reload.status).to be(false)
    end

    it "no avisa a la lista de espera si la clase ya empezó" do
      session = create(:class_session, start_time: 1.hour.ago, end_time: 1.hour.from_now)
      reservation = reserve(session)
      expect(NotifyWaitlistJob).not_to receive(:perform_async)
      reservation.cancel!
    end

    it "no avisa de un lugar en una clase que se cerró al quedar vacía" do
      session = create(:class_session, start_time: 40.minutes.from_now, end_time: 100.minutes.from_now)
      reservation = reserve(session)
      expect(NotifyWaitlistJob).not_to receive(:perform_async)
      reservation.cancel!
    end
  end
end
