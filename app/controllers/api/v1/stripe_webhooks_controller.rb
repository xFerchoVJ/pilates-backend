class Api::V1::StripeWebhooksController < ApplicationController
  skip_before_action :set_current_user

  def receive
    payload = request.body.read
    sig_header = request.env["HTTP_STRIPE_SIGNATURE"]

    event = construct_stripe_event(payload, sig_header)
    return render(json: event, status: :bad_request) if event.is_a?(Hash) && event[:error]

    case event.type
    when "payment_intent.succeeded"
      fulfill(event.data.object)
    when "payment_intent.payment_failed"
      mark_as_failed(event.data.object)
    when "charge.succeeded"
      # Respaldo: obtener el PaymentIntent desde el Charge
      with_payment_intent_of(event.data.object) { |payment_intent| fulfill(payment_intent) }
    when "charge.failed"
      with_payment_intent_of(event.data.object) { |payment_intent| mark_as_failed(payment_intent) }
    end

    render json: { status: "ok" }
  end

  private

  def construct_stripe_event(payload, sig_header)
    Stripe::Webhook.construct_event(payload, sig_header, ENV["STRIPE_WEBHOOK_SECRET"])
  rescue JSON::ParserError => e
    { error: "Invalid payload: #{e.message}" }
  rescue Stripe::SignatureVerificationError => e
    { error: "Invalid signature: #{e.message}" }
  end

  def with_payment_intent_of(charge)
    return if charge.payment_intent.blank?

    yield Stripe::PaymentIntent.retrieve(charge.payment_intent)
  end

  # Si la entrega falla, la excepción llega a Stripe como error y Stripe reintenta.
  def fulfill(payment_intent)
    Rails.logger.info "Pago exitoso: #{payment_intent.id}"
    Payments::FulfillPaymentService.new(payment_intent: payment_intent).call
  end

  # Los eventos pueden llegar en desorden: un fallo nunca pisa un pago ya exitoso.
  def mark_as_failed(payment_intent)
    Rails.logger.info "Pago fallido: #{payment_intent.id}"
    Transaction.transaction do
      transaction = Payments.find_transaction(payment_intent, lock: true)
      transaction.update!(status: :failed) if transaction&.pending?
    end
  end
end
