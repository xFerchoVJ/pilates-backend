require "rails_helper"

RSpec.describe "Reservar y cancelar" do
  let(:user) { student }

  def cancel(reservation, by: nil)
    Reservations::CancelService.new(reservation: reservation, cancelled_by: by).call
  end

  describe "reservar" do
    it "guarda de qué paquete salió la clase" do
      package = give_package(user, classes: 3)
      expect(book(user, class_at(2.days.from_now))[:success]).to be(true)

      expect(user.reservations.sole).to have_attributes(paid_with: "package", user_class_package_id: package.id)
      expect(package.reload.remaining_classes).to eq(2)
    end

    it "marca el paquete como terminado al usar la última clase" do
      package = give_package(user, classes: 1)
      book(user, class_at(2.days.from_now))
      expect(package.reload).to have_attributes(remaining_classes: 0, status: "completed")
    end

    it "no permite reservar una clase cerrada ni una que ya empezó" do
      package = give_package(user)
      closed = class_at(2.days.from_now)
      closed.soft_delete!

      expect(book(user, closed)[:success]).to be(false)
      expect(book(user, class_at(5.minutes.ago))[:success]).to be(false)
      expect(package.reload.remaining_classes).to eq(5)
    end

    it "puede volver a reservar la misma clase y lugar después de cancelar" do
      package = give_package(user)
      session = class_at(2.days.from_now)
      space = free_space(session)
      book(user, session, space: space)
      cancel(user.reservations.active.sole)

      expect(book(user, session, space: space)[:success]).to be(true)
      expect(user.reservations.active.count).to eq(1)
      expect(package.reload.remaining_classes).to eq(4)
    end

    it "no guarda el correo de la alumna en el movimiento" do
      give_package(user)
      book(user, class_at(2.days.from_now))
      expect(user.transactions.sole.payment_intent_id).not_to include(user.email)
    end
  end

  describe "cancelar" do
    it "conserva la reserva como cancelada, con fecha y quién la canceló" do
      give_package(user)
      book(user, class_at(2.days.from_now))
      reservation = user.reservations.sole

      cancel(reservation, by: user)

      expect(reservation.reload).to have_attributes(status: false, cancelled_by_id: user.id)
      expect(reservation.cancelled_at).to be_present
      expect(reservation.class_space.reload).to be_available
    end

    it "devuelve la clase al mismo paquete del que salió" do
      first = give_package(user, classes: 1)
      second = give_package(user, classes: 5)
      sessions = [ class_at(2.days.from_now), class_at(3.days.from_now) ]
      sessions.each { |session| book(user, session) }
      reservation = user.reservations.find_by!(user_class_package: first)

      cancel(reservation)

      expect(first.reload).to have_attributes(remaining_classes: 1, status: "active")
      expect(second.reload.remaining_classes).to eq(4)
    end

    it "no devuelve dos veces si se cancela dos veces" do
      package = give_package(user)
      book(user, class_at(2.days.from_now))
      copies = Array.new(2) { Reservation.find(user.reservations.sole.id) }
      copies.each { |copy| cancel(copy) }
      expect(package.reload.remaining_classes).to eq(5)
    end

    it "una reserva agregada a mano no regala una clase al cancelarla" do
      package = give_package(user)
      book(user, class_at(2.days.from_now))
      session = class_at(3.days.from_now)
      manual = Reservation.create!(user: user, class_session: session, class_space: free_space(session), paid_with: "manual")

      cancel(manual)
      expect(package.reload.remaining_classes).to eq(4)
      expect(user.class_credits).to be_empty
    end

    it "devuelve un crédito cuando la clase se pagó con tarjeta" do
      session = class_at(2.days.from_now)
      reservation = Reservation.create!(user: user, class_session: session, class_space: free_space(session), paid_with: "payment")
      cancel(reservation)
      expect(user.class_credits.unused.count).to eq(1)
    end

    it "reactiva el mismo crédito cuando se reservó con crédito" do
      credit = ClassCredit.create!(user: user, status: "unused")
      book(user, class_at(2.days.from_now))
      expect(credit.reload).to be_used

      cancel(user.reservations.sole)
      expect(credit.reload).to have_attributes(status: "unused", used_at: nil)
      expect(user.class_credits.count).to eq(1)
    end

    it "con menos de 6 horas cancela sin devolver (regla actual)" do
      package = give_package(user)
      book(user, class_at(5.hours.from_now))
      cancel(user.reservations.sole)
      expect(user.reservations.active).to be_empty
      expect(package.reload.remaining_classes).to eq(4)
    end

    it "si el paquete ya venció, devuelve la clase sin reactivarlo" do
      package = give_package(user, expires_at: 1.day.from_now)
      book(user, class_at(10.days.from_now))
      travel(2.days) do
        DeactivePastClassPackagesJob.new.perform
        cancel(user.reservations.sole)
      end
      expect(package.reload).to have_attributes(remaining_classes: 5, status: "inactive")
    end

    it "no cancela una clase que ya terminó, para no perder el historial" do
      session = class_at(2.days.ago)
      reservation = Reservation.create!(user: user, class_session: session, class_space: free_space(session))
      expect(cancel(reservation)).to include(success: false)
      expect(reservation.reload.status).to be(true)
    end
  end

  # Reservas creadas antes de esta versión: no tienen paid_with.
  describe "cancelar reservas anteriores al cambio" do
    def legacy(session, **attributes)
      Reservation.create!(user: user, class_session: session, class_space: free_space(session), **attributes)
    end

    def redeem(package, at:)
      Transaction.create!(user: user, amount: 0, currency: "mxn", transaction_type: "class_redeemed", reference: package,
                          status: "succeeded", payment_intent_id: "x-#{SecureRandom.hex(3)}", created_at: at)
    end

    it "usa el movimiento creado junto con la reserva" do
      first = give_package(user, classes: 0, status: "completed")
      second = give_package(user, classes: 4)
      old = legacy(class_at(2.days.from_now), created_at: 40.seconds.ago)
      redeem(first, at: 40.seconds.ago)
      legacy(class_at(3.days.from_now), created_at: 5.seconds.ago)
      redeem(second, at: 5.seconds.ago)

      cancel(old)
      expect(first.reload).to have_attributes(remaining_classes: 1, status: "active")
      expect(second.reload.remaining_classes).to eq(4)
    end

    it "no regala una clase si la reserva se agregó a mano" do
      package = give_package(user, classes: 4)
      redeem(package, at: 1.day.ago)
      cancel(legacy(class_at(2.days.from_now)))
      expect(package.reload.remaining_classes).to eq(4)
    end

    it "no confunde una agregada a mano con otra pagada en el mismo segundo" do
      package = give_package(user, classes: 4)
      moment = 1.hour.ago
      before = legacy(class_at(2.days.from_now), created_at: moment - 0.5.seconds)
      paid = legacy(class_at(3.days.from_now), created_at: moment)
      redeem(package, at: moment + 0.01.seconds)
      after = legacy(class_at(4.days.from_now), created_at: moment + 0.5.seconds)

      [ before, after ].each { |manual| cancel(manual) }
      expect(package.reload.remaining_classes).to eq(4)

      cancel(paid)
      expect(package.reload.remaining_classes).to eq(5)
    end
  end
end
