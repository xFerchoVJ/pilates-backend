require "rails_helper"

RSpec.describe CleanupPastClassSessionsJob do
  def create_session(start_time:, end_time: start_time + 1.hour)
    create(:class_session, start_time: start_time, end_time: end_time)
  end

  def reserve(session, user = create(:user, role: "user"), space: nil)
    space ||= session.class_spaces.where(status: :available).first
    Reservation.create!(user: user, class_session: session, class_space: space)
  end

  describe "historial de asistencias" do
    it "registra las asistencias de clases finalizadas sin borrarlas todavía" do
      session = create_session(start_time: 2.days.ago)
      reservation = reserve(session)

      expect { described_class.new.perform }.to change(ClassAttendance, :count).by(1)

      attendance = ClassAttendance.last
      expect(attendance).to have_attributes(
        user_id: reservation.user_id,
        class_session_id: session.id,
        class_name: session.name,
        instructor_id: session.instructor_id,
        lounge_id: session.lounge_id,
        space_label: reservation.class_space.label
      )
      expect(ClassSession.exists?(session.id)).to be(true)
    end

    it "es idempotente entre corridas" do
      reserve(create_session(start_time: 2.days.ago))

      described_class.new.perform
      expect { described_class.new.perform }.not_to change(ClassAttendance, :count)
    end

    it "nunca borra clases viejas ni sus reservas" do
      finished = create_session(start_time: 60.days.ago)
      reservation = reserve(finished)
      closed = create_session(start_time: 60.days.ago)
      closed.update_column(:deleted_at, 60.days.ago)

      2.times { described_class.new.perform }

      expect(ClassSession.exists?(finished.id)).to be(true)
      expect(ClassSession.exists?(closed.id)).to be(true)
      expect(reservation.reload).to have_attributes(status: true, class_session_id: finished.id)
    end

    it "no cuenta como asistencia una reserva cancelada" do
      reserve(create_session(start_time: 2.days.ago)).update_columns(status: false)
      expect { described_class.new.perform }.not_to change(ClassAttendance, :count)
    end

    it "no registra clases futuras ni clases canceladas (soft delete)" do
      reserve(create_session(start_time: 1.day.from_now))
      cancelled = create_session(start_time: 2.days.ago)
      reserve(cancelled)
      cancelled.soft_delete!

      expect { described_class.new.perform }.not_to change(ClassAttendance, :count)
    end
  end

  describe "clases viejas con lista de espera" do
    it "no manda avisos de lugar liberado" do
      session = create_session(start_time: 10.days.ago)
      reserve(session)
      waitlisted = create(:user, role: "user")
      phone_for(waitlisted)
      ClassWaitlistNotification.create!(class_session: session, user: waitlisted)

      3.times { described_class.new.perform }
      expect(expo.messages).to be_empty
    end
  end

  describe "cierre de clases vacías" do
    def closed?(session)
      session.reload.deleted_at.present?
    end

    it "cierra la que nunca tuvo reservas" do
      session = create_session(start_time: 50.minutes.from_now)
      described_class.new.perform
      expect(closed?(session)).to be(true)
    end

    it "cierra la que tuvo una reserva y se canceló, y conserva esa reserva" do
      session = create_session(start_time: 40.minutes.from_now)
      reservation = reserve(session)
      Reservations::CancelService.new(reservation: reservation).call
      2.times { described_class.new.perform }
      expect(closed?(session)).to be(true)
      expect(reservation.reload.status).to be(false)
    end

    it "no cierra la que tiene una activa y una cancelada" do
      session = create_session(start_time: 50.minutes.from_now)
      cancelled = reserve(session)
      reserve(session)
      Reservations::CancelService.new(reservation: cancelled).call
      described_class.new.perform
      expect(closed?(session)).to be(false)
    end

    it "la que se vacía faltando 40 minutos se cierra en ese momento, sin esperar al job" do
      session = create_session(start_time: 40.minutes.from_now)
      Reservations::CancelService.new(reservation: reserve(session)).call
      expect(session.reload).to have_attributes(deleted_at: be_present, closed_reason: "empty")
    end

    it "la que se vacía 5 minutos antes también se cierra" do
      session = create_session(start_time: 5.minutes.from_now)
      Reservations::CancelService.new(reservation: reserve(session)).call
      expect(closed?(session)).to be(true)
    end

    it "la que se vacía con más de una hora sigue abierta" do
      session = create_session(start_time: 61.minutes.from_now)
      Reservations::CancelService.new(reservation: reserve(session)).call
      expect(closed?(session)).to be(false)
    end

    it "la que se vacía porque la alumna eliminó su cuenta también se cierra" do
      session = create_session(start_time: 40.minutes.from_now)
      user = student
      reserve(session, user)
      Users::AnonymizeService.new(user: user).call
      expect(closed?(session)).to be(true)
    end

    it "cierra la que ya empezó sin nadie, por si el job no corrió a tiempo" do
      session = create_session(start_time: 10.minutes.ago)
      described_class.new.perform
      expect(closed?(session)).to be(true)
    end

    it "cierra aunque quien la daba ya no sea instructora" do
      session = create_session(start_time: 40.minutes.from_now)
      session.instructor.update!(role: "user")
      described_class.new.perform
      expect(closed?(session)).to be(true)
    end

    it "correr dos veces no cambia la hora ni el motivo del cierre" do
      session = create_session(start_time: 40.minutes.from_now)
      described_class.new.perform
      first = session.reload.deleted_at
      travel(5.minutes) { described_class.new.perform }
      expect(session.reload.deleted_at).to eq(first)
    end

    it "una clase cerrada no acepta reservas, ni agregadas a mano" do
      session = create_session(start_time: 40.minutes.from_now)
      described_class.new.perform
      session.reload
      expect(Reservation.new(user: student, class_session: session, class_space: free_space(session), paid_with: "manual")).to be_invalid
    end
  end
end
