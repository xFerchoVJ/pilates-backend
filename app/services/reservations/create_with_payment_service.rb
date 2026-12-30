class Reservations::CreateWithPaymentService
  def initialize(class_session_id:, user:, class_space_id:, coupon_code: nil)
    @class_session_id = class_session_id
    @user = user
    @class_space_id = class_space_id
    @coupon_code = coupon_code&.to_s&.strip

    @discount_amount = 0
    @final_amount = nil
    @coupon = nil
  end

  def call
    return validate_required_params unless valid_required_params?

    result = reserve_with_balance
    return result if result

    apply_coupon_result = apply_coupon_if_any
    return apply_coupon_result unless apply_coupon_result[:success]

    create_payment_intent
  end

  private

  def validate_required_params
    return failure("El id de la clase es requerido") if @class_session_id.blank?
    return failure("El usuario es requerido") if @user.blank?
    failure("El espacio de clase es requerido") if @class_space_id.blank?
  end

  def valid_required_params?
    @class_session_id.present? && @user.present? && @class_space_id.present?
  end

  # Revisa la clase y cobra con crédito o paquete en una sola transacción, con la alumna
  # y la clase bloqueadas: dos solicitudes a la vez no gastan el mismo crédito ni toman
  # el mismo lugar. Regresa nil si no tiene saldo y hay que cobrar con tarjeta.
  def reserve_with_balance
    result = nil
    ActiveRecord::Base.transaction do
      @user.lock!
      @class_session = ClassSession.active.lock.find_by(id: @class_session_id)
      result = unavailable_reason || pay_with_balance
      raise ActiveRecord::Rollback if result && !result[:success]
    end
    result
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error "Error de validación al reservar: #{e.message}"
    failure("Error de validación: #{e.record.errors.full_messages.join(', ')}")
  rescue => e
    Rails.logger.error "Error al crear la reserva: #{e.message}"
    failure("Error al crear la reserva")
  end

  def unavailable_reason
    return failure("La clase no fue encontrada") unless @class_session
    return failure("La clase ya empezó") if @class_session.start_time <= Time.current
    return failure("La clase no tiene espacios") if @class_session.class_spaces.empty?
    return failure("La clase no tiene espacios disponibles") if @class_session.full?

    @class_space = @class_session.class_spaces.find_by(id: @class_space_id)
    return failure("El espacio de clase no fue encontrado") unless @class_space
    return failure("El espacio de clase no está disponible") unless @class_space.available?

    failure("Ya tienes una reserva para esta clase") if @user.reservations.by_class_session(@class_session_id).active.exists?
  end

  def pay_with_balance
    return reserve_with_credit if available_credit?
    return reserve_with_package if available_package?

    failure("Has alcanzado el límite diario de clases de tu membresía") if unlimited_daily_limit_exceeded?
  end

  def available_credit?
    @credit = @user.class_credits
                   .unused
                   .not_expired
                   .order(Arel.sql("expires_at ASC NULLS LAST"), :created_at)
                   .lock
                   .first
  end

  def reserve_with_credit
    reservation = create_reservation!(paid_with: "credit")
    @credit.update!(status: "used", used_at: Time.current, reservation: reservation)
    create_transaction!(type: :class_credit_used, reference: @credit, reservation: reservation)
    success(client_secret: nil)
  end

  def available_package?
    @package ||= @user.user_class_packages.active
                .joins(:class_package)
                .where("user_class_packages.expires_at IS NULL OR user_class_packages.expires_at >= ?", Time.current)
                .order("class_packages.unlimited DESC")
                .first
    return false unless @package

    if @package.class_package.unlimited?
      !exceeded_unlimited_daily_limit?
    else
      @package.remaining_classes > 0
    end
  end

  def exceeded_unlimited_daily_limit?
    return false unless @package&.class_package&.unlimited?

    daily_limit = @package.class_package.daily_limit
    return false unless daily_limit

    reservations_for_class_day = @user.reservations
                                      .active
                                      .joins(:class_session)
                                      .where(class_sessions: { start_time: @class_session.start_time.in_time_zone.all_day })
                                      .count

    if reservations_for_class_day >= daily_limit
      @unlimited_daily_limit_exceeded = true
      return true
    end

    false
  end

  def unlimited_daily_limit_exceeded?
    @unlimited_daily_limit_exceeded == true
  end

  def reserve_with_package
    reservation = create_reservation!(paid_with: "package", user_class_package: @package)
    @package.consume_class!
    create_transaction!(type: :class_redeemed, reference: @package, reservation: reservation)
    success(client_secret: nil)
  end

  def create_payment_intent
    amount_cents = @final_amount.presence || (@class_session.price.to_d * 100).to_i
    service = Payments::PaymentIntentService.new(
      user: @user,
      amount: amount_cents,
      currency: "mxn",
      transaction_type: Transaction.transaction_types[:class_payment],
      reference: @class_session,
      reference_type: "ClassSession",
      metadata: {
        user_id: @user.id,
        class_session_id: @class_session.id,
        class_space_id: @class_space_id,
        coupon_code: @coupon&.code || nil,
        discount_cents: @discount_amount || 0
      }
    )

    result = service.call
    result[:success] ? success(client_secret: result[:client_secret]) : failure(result[:message])
  rescue => e
    Rails.logger.error "Error al crear la reserva con pago: #{e.message}"
    failure("Error interno.")
  end

  def create_reservation!(**attributes)
    Reservation.create!(user: @user, class_session: @class_session, class_space: @class_space, **attributes)
  end

  def create_transaction!(type:, reference:, reservation:)
    Transaction.create!(
      user: @user,
      amount: 0,
      currency: "mxn",
      transaction_type: type,
      reference: reference,
      status: :succeeded,
      payment_intent_id: "reserva-#{reservation.id}",
      metadata: { reservation_id: reservation.id }
    )
  end

  def apply_coupon_if_any
    return success({}) unless @coupon_code.present?

    result = Coupons::ValidateAndApplyService.new(
      coupon_code: @coupon_code,
      price_cents: (@class_session.price.to_d * 100).to_i,
      user: @user,
      context: { class_session_id: @class_session.id }
    ).call

    unless result[:success]
      return failure(result[:message])
    end

    @coupon = result[:coupon]
    @discount_amount = result[:discount_cents]
    @final_amount = result[:final_amount_cents]

    success({})
  end

  def success(data)
    { success: true }.merge(data)
  end

  def failure(message)
    { success: false, message: message }
  end
end
