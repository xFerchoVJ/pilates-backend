require "rails_helper"

RSpec.describe CleanupPastClassSessionsJob do
  let(:push_service) { instance_double(Notifications::PushNotificationsService, call: { success: true }) }

  before do
    allow(Notifications::PushNotificationsService).to receive(:new).and_return(push_service)
  end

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

    it "conserva las asistencias después del hard delete" do
      session = create_session(start_time: 10.days.ago)
      reserve(session)

      described_class.new.perform

      expect(ClassSession.exists?(session.id)).to be(false)
      expect(ClassAttendance.where(class_session_id: session.id).count).to eq(1)
    end

    it "no registra clases futuras ni clases canceladas (soft delete)" do
      reserve(create_session(start_time: 1.day.from_now))
      cancelled = create_session(start_time: 2.days.ago)
      reserve(cancelled)
      cancelled.soft_delete!

      expect { described_class.new.perform }.not_to change(ClassAttendance, :count)
    end
  end

  describe "hard delete de clases con lista de espera" do
    it "borra la clase sin mandar pushes de lugar liberado" do
      session = create_session(start_time: 10.days.ago)
      reserve(session)
      waitlisted = create(:user, role: "user")
      waitlisted.devices.create!(expo_push_token: "ExponentPushToken[test]")
      ClassWaitlistNotification.create!(class_session: session, user: waitlisted)

      described_class.new.perform

      expect(ClassSession.exists?(session.id)).to be(false)
      expect(ClassWaitlistNotification.where(class_session_id: session.id)).to be_empty
      expect(Notifications::PushNotificationsService).not_to have_received(:new)
    end
  end
end
