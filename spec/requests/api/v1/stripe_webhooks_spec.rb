require "rails_helper"

RSpec.describe "Webhook de Stripe", type: :request do
  let(:user) { student }
  let(:class_package) { create(:class_package, class_count: 8, unlimited: false, expires_in_days: 30) }

  def payment(reference:, type:, id: "pi_#{SecureRandom.hex(4)}")
    Transaction.create!(user: user, amount: 20_000, currency: "mxn", transaction_type: type,
                        reference: reference, payment_intent_id: id)
  end

  def intent(transaction, metadata = {})
    OpenStruct.new(id: transaction.payment_intent_id,
                   metadata: { "transaction_id" => transaction.id.to_s }.merge(metadata.transform_keys(&:to_s)))
  end

  def send_event(type, object)
    allow(Stripe::Webhook).to receive(:construct_event)
      .and_return(OpenStruct.new(type: type, data: OpenStruct.new(object: object)))
    post "/api/v1/stripe_webhooks", params: "{}", headers: { "HTTP_STRIPE_SIGNATURE" => "firma" }
  end

  def pay_class(class_session, space)
    transaction = payment(reference: class_session, type: "class_payment")
    send_event("payment_intent.succeeded",
               intent(transaction, class_session_id: class_session.id.to_s, class_space_id: space.id.to_s))
    transaction.reload
  end

  it "rechaza un evento sin firma válida" do
    transaction = payment(reference: class_package, type: "package_purchase")
    post "/api/v1/stripe_webhooks", params: { type: "payment_intent.succeeded" }.to_json,
                                    headers: { "HTTP_STRIPE_SIGNATURE" => "t=1,v1=falsa", "CONTENT_TYPE" => "application/json" }
    expect(response).to have_http_status(:bad_request)
    expect(transaction.reload).to be_pending
  end

  describe "compra de paquete" do
    let(:transaction) { payment(reference: class_package, type: "package_purchase") }

    it "entrega el paquete una sola vez aunque el evento se repita" do
      3.times { send_event("payment_intent.succeeded", intent(transaction)) }

      expect(response).to have_http_status(:ok)
      expect(user.user_class_packages.sole).to have_attributes(remaining_classes: 8, status: "active")
      expect(transaction.reload).to be_succeeded
    end

    it "si la entrega falla, no la da por pagada y el reintento sí la entrega" do
      attempts = 0
      allow(UserClassPackage).to receive(:create!).and_wrap_original do |original, *args, **kwargs|
        attempts += 1
        raise ActiveRecord::ConnectionTimeoutError, "sin conexión" if attempts == 1

        original.call(*args, **kwargs)
      end

      expect { send_event("payment_intent.succeeded", intent(transaction)) }.to raise_error(ActiveRecord::ConnectionTimeoutError)
      expect(transaction.reload).to be_pending

      send_event("payment_intent.succeeded", intent(transaction))
      expect(transaction.reload).to be_succeeded
      expect(user.user_class_packages.count).to eq(1)
    end

    it "un evento de fallo que llega tarde no pisa un pago exitoso" do
      send_event("payment_intent.succeeded", intent(transaction))
      send_event("payment_intent.payment_failed", intent(transaction))
      expect(transaction.reload).to be_succeeded

      send_event("payment_intent.succeeded", intent(transaction))
      expect(user.user_class_packages.count).to eq(1)
    end

    it "entrega si el primer intento de cobro falló y el segundo pasó" do
      send_event("payment_intent.payment_failed", intent(transaction))
      expect(transaction.reload).to be_failed
      send_event("payment_intent.succeeded", intent(transaction))
      expect(user.user_class_packages.count).to eq(1)
    end
  end

  describe "pago de una clase" do
    let(:session) { class_at(2.days.from_now) }

    it "crea la reserva y guarda que se pagó con tarjeta" do
      space = free_space(session)
      transaction = pay_class(session, space)

      reservation = user.reservations.sole
      expect(reservation).to have_attributes(class_space_id: space.id, paid_with: "payment", status: true)
      expect(transaction.reference).to eq(reservation)
      expect(user.class_credits).to be_empty
    end

    it "si el lugar se ocupó mientras pagaba, recibe un crédito de clase" do
      space = free_space(session)
      Reservation.create!(user: student, class_session: session, class_space: space)

      transaction = pay_class(session, space)

      expect(transaction).to be_succeeded
      expect(user.reservations).to be_empty
      credit = user.class_credits.sole
      expect(credit).to be_unused
      expect(transaction.metadata).to include("class_credit_id" => credit.id)
    end

    it "si la clase se cerró mientras pagaba, recibe un crédito de clase" do
      space = free_space(session)
      session.soft_delete!
      pay_class(session, space)
      expect(user.reservations).to be_empty
      expect(user.class_credits.unused.count).to eq(1)
    end

    it "le avisa por correo que recibió el crédito" do
      ActiveJob::Base.queue_adapter = :test
      space = free_space(session)
      Reservation.create!(user: student, class_session: session, class_space: space)

      transaction = nil
      expect { transaction = pay_class(session, space) }.to have_enqueued_mail(UserMailer, :payment_converted_to_credit)

      mail = UserMailer.payment_converted_to_credit(transaction)
      expect(mail.to).to eq([ user.email ])
      expect(mail.body.encoded).to include(session.name, "clase a favor")
      expect(user.class_credits.sole.expires_at).to be_nil
    end

    it "repetir el evento no regala otro crédito" do
      space = free_space(session)
      Reservation.create!(user: student, class_session: session, class_space: space)
      transaction = payment(reference: session, type: "class_payment")
      event = intent(transaction, class_session_id: session.id.to_s, class_space_id: space.id.to_s)
      2.times { send_event("payment_intent.succeeded", event) }
      expect(user.class_credits.count).to eq(1)
    end
  end
end
