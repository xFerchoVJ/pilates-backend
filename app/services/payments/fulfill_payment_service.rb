# Marca un pago como exitoso y entrega lo comprado, todo o nada.
#
# Stripe puede repetir un evento, mandar dos a la vez o en desorden. El bloqueo sobre la
# transacción hace que solo el primero entregue. Si la entrega falla, la excepción
# revierte todo y el webhook responde error, para que Stripe lo reintente.
class Payments::FulfillPaymentService
  def initialize(payment_intent:)
    @payment_intent = payment_intent
  end

  def call
    Transaction.transaction do
      @transaction = Payments.find_transaction(@payment_intent, lock: true)
      if @transaction && !@transaction.succeeded? && !@transaction.refunded?
        @transaction.update!(status: :succeeded)
        deliver
      end
    end
  end

  private

  def deliver
    case @transaction.transaction_type
    when "class_payment"
      deliver_class
      finalize_coupon
    when "package_purchase"
      deliver_package
    end
  end

  def deliver_package
    class_package = @transaction.reference
    purchased_at = Time.current

    UserClassPackage.create!(
      user: @transaction.user,
      class_package: class_package,
      remaining_classes: class_package.unlimited? ? 0 : class_package.class_count,
      purchased_at: purchased_at,
      status: "active",
      expires_at: class_package.expires_in_days.present? ? purchased_at + class_package.expires_in_days.days : nil
    )
  end

  def deliver_class
    user = User.lock.find(@transaction.user_id)
    class_session = ClassSession.active.lock.find_by(id: metadata["class_session_id"])
    class_space = class_session&.class_spaces&.find_by(id: metadata["class_space_id"])

    if class_space&.available? && !user.reservations.active.exists?(class_session: class_session)
      reservation = Reservation.create!(user: user, class_session: class_session, class_space: class_space, paid_with: "payment")
      @transaction.update!(reference: reservation)
    else
      give_credit_instead(user)
    end
  end

  # Ya pagó, pero el lugar se ocupó o la clase se cerró mientras tanto.
  def give_credit_instead(user)
    credit = ClassCredit.create!(user: user, status: "unused")
    @transaction.update!(
      metadata: (@transaction.metadata || {}).merge("class_credit_id" => credit.id, "reason" => "lugar_no_disponible")
    )
    Rails.logger.warn "Pago #{@transaction.id}: el lugar ya no estaba disponible, se entregó el crédito #{credit.id}"
    transaction = @transaction
    ActiveRecord.after_all_transactions_commit { UserMailer.payment_converted_to_credit(transaction).deliver_later }
  end

  def finalize_coupon
    return if metadata["coupon_code"].blank?

    coupon = Coupon.find_by(code: metadata["coupon_code"])
    return unless coupon

    result = Coupons::FinalizeUsageService.new(coupon: coupon, user: @transaction.user, transaction: @transaction).call
    Rails.logger.error "Error al finalizar uso del cupón: #{result[:message]}" unless result[:success]
  end

  def metadata
    @payment_intent.metadata
  end
end
