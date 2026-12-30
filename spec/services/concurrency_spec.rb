require "rails_helper"

# Estas pruebas usan hilos y conexiones reales, por eso no corren dentro de una transacción.
RSpec.describe "Operaciones simultáneas" do
  self.use_transactional_tests = false

  before { allow(UserMailer).to receive_message_chain(:reservation_confirmation, :deliver_later) }

  after do
    tables = ActiveRecord::Base.connection.tables - %w[schema_migrations ar_internal_metadata]
    ActiveRecord::Base.connection.truncate_tables(*tables)
  end

  # Alarga el tramo crítico para que, sin bloqueo, las dos operaciones se encimen siempre.
  def slow_down(klass, method)
    allow_any_instance_of(klass).to receive(method).and_wrap_original do |original, *args|
      sleep 0.2
      original.call(*args)
    end
  end

  it "dos reservas a la vez no gastan la misma última clase del paquete" do
    user = student
    package = give_package(user, classes: 1)
    sessions = [ class_at(2.days.from_now), class_at(3.days.from_now) ]
    allow(Stripe::PaymentIntent).to receive(:create).and_raise(Stripe::APIConnectionError)
    slow_down(Reservation, :reserve_class_space)

    results = run_together(*sessions.map { |session| -> { book(User.find(user.id), session)[:success] } })

    expect(results).to contain_exactly(true, false)
    expect(user.reservations.count).to eq(1)
    expect(package.reload.remaining_classes).to eq(0)
  end

  it "dos reservas a la vez no gastan el mismo crédito suelto" do
    user = student
    ClassCredit.create!(user: user, status: "unused")
    sessions = [ class_at(2.days.from_now), class_at(3.days.from_now) ]
    allow(Stripe::PaymentIntent).to receive(:create).and_raise(Stripe::APIConnectionError)
    slow_down(Reservation, :reserve_class_space)

    run_together(*sessions.map { |session| -> { book(User.find(user.id), session) } })
    expect(user.reservations.count).to eq(1)
  end

  it "dos alumnas no se quedan con el mismo lugar" do
    session = class_at(2.days.from_now)
    space = free_space(session)
    users = Array.new(2) { student.tap { |user| give_package(user) } }
    slow_down(Reservation, :reserve_class_space)

    run_together(*users.map { |user| -> { book(user, session, space: ClassSpace.find(space.id)) } })
    expect(session.reservations.active.count).to eq(1)
    expect(users.sum { |user| user.user_class_packages.sole.remaining_classes }).to eq(9)
  end

  it "la misma alumna no queda dos veces en una clase" do
    user = student
    give_package(user)
    session = class_at(2.days.from_now)
    slow_down(Reservation, :reserve_class_space)

    run_together(*session.class_spaces.first(2).map { |space| -> { book(User.find(user.id), session, space: space) } })
    expect(user.reservations.active.count).to eq(1)
  end

  it "cancelar dos veces a la vez devuelve una sola clase" do
    user = student
    package = give_package(user)
    book(user, class_at(2.days.from_now))
    id = user.reservations.sole.id

    run_together(*Array.new(2) { -> { Reservations::CancelService.new(reservation: Reservation.find(id)).call } })
    expect(package.reload.remaining_classes).to eq(5)
  end

  it "dos avisos de pago a la vez entregan un solo paquete" do
    user = student
    class_package = create(:class_package, unlimited: false, class_count: 8)
    transaction = Transaction.create!(user: user, amount: 100, currency: "mxn", transaction_type: "package_purchase",
                                      reference: class_package, payment_intent_id: "pi_doble")
    intent = OpenStruct.new(id: "pi_doble", metadata: { "transaction_id" => transaction.id.to_s })
    slow_down(Transaction, :update!)

    run_together(*Array.new(2) { -> { Payments::FulfillPaymentService.new(payment_intent: intent).call } })
    expect(user.user_class_packages.count).to eq(1)
  end

  it "el cierre automático no cierra una clase que alguien está reservando" do
    user = student
    give_package(user)
    session = class_at(40.minutes.from_now)
    slow_down(Reservation, :reserve_class_space)

    booking, = run_together(-> { book(user, session)[:success] }, -> { sleep 0.05; CleanupPastClassSessionsJob.new.perform })
    expect(session.reload.deleted_at.nil?).to eq(booking)
    expect(session.reservations.active.count).to eq(booking ? 1 : 0)
  end

  it "el cierre automático y un alta a mano no dejan una reserva en una clase cerrada" do
    user = student
    session = class_at(40.minutes.from_now)
    space = free_space(session)
    slow_down(ClassSession, :soft_delete!)

    _, added = run_together(
      -> { CleanupPastClassSessionsJob.new.perform },
      -> { sleep 0.05; Reservation.create(user: user, class_session: ClassSession.find(session.id), class_space: ClassSpace.find(space.id), paid_with: "manual").persisted? }
    )
    expect(session.reload.deleted_at.nil?).to eq(added)
    expect(session.reservations.active.count).to eq(added ? 1 : 0)
  end

  it "cancelar la última reserva y reservar a la vez no deja a nadie en una clase cerrada" do
    leaving, arriving = student, student
    give_package(arriving)
    session = class_at(40.minutes.from_now)
    reservation = Reservation.create!(user: leaving, class_session: session, class_space: free_space(session), paid_with: "manual")
    slow_down(ClassSession, :soft_delete!)

    _, booked = run_together(
      -> { Reservations::CancelService.new(reservation: Reservation.find(reservation.id)).call },
      -> { sleep 0.05; book(arriving, session)[:success] }
    )
    expect(session.reload.deleted_at.nil?).to eq(booked)
    expect(session.reservations.active.count).to eq(booked ? 1 : 0)
  end

  it "dos procesos con el mismo recordatorio mandan uno solo" do
    user = student
    phone_for(user)
    session = class_at(55.minutes.from_now)
    travel_to(1.day.ago) { Reservation.create!(user: user, class_session: session, class_space: free_space(session), paid_with: "manual") }

    run_together(*Array.new(3) { -> { NotificateClassSessionJob.new.perform } })
    expect(expo.messages.size).to eq(1)
  end

  it "agregar a mano y reservar a la vez no se bloquean entre sí" do
    user = student
    give_package(user)
    session = class_at(2.days.from_now)
    first, second = session.class_spaces.first(2)

    results = run_together(
      -> { Reservation.create(user: User.find(user.id), class_session: ClassSession.find(session.id), class_space: first, paid_with: "manual").persisted? },
      -> { book(User.find(user.id), session, space: second)[:success] }
    )
    expect(results.count(true)).to eq(1)
    expect(user.reservations.active.count).to eq(1)
  end
end
