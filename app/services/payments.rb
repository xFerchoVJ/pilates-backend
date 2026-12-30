module Payments
  # Localiza la transacción de un PaymentIntent de Stripe.
  def self.find_transaction(payment_intent, lock: false)
    scope = lock ? Transaction.lock : Transaction
    transaction_id = payment_intent.metadata["transaction_id"]
    # Respaldo: buscar por payment_intent_id si no hay metadata
    transaction_id ? scope.find_by(id: transaction_id) : scope.find_by(payment_intent_id: payment_intent.id)
  end
end
