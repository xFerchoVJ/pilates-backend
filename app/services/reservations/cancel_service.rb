class Reservations::CancelService
  REFUND_WINDOW = 6.hours

  def initialize(reservation:, cancelled_by: nil)
    @reservation = reservation
    @cancelled_by = cancelled_by
  end

  # Es idempotente: cancelar una reserva ya cancelada no devuelve nada más.
  def call
    Reservation.transaction do
      # Mismo orden que al reservar (alumna, clase), para no bloquearse entre sí.
      @user = User.lock.find(@reservation.user_id)
      @class_session = ClassSession.lock.find(@reservation.class_session_id)
      @reservation.lock!

      if !@reservation.status?
        { success: true, message: "La reserva ya estaba cancelada" }
      elsif @class_session.end_time <= Time.current
        { success: false, message: "La clase ya terminó" }
      else
        give_back_class if refundable?
        @reservation.cancel!(by: @cancelled_by)
        { success: true, message: "Reserva cancelada correctamente" }
      end
    end
  end

  private

  # La reserva siempre se puede cancelar, pero la clase solo se devuelve si faltan
  # más de 6 horas.
  def refundable?
    Time.current < (@class_session.start_time - REFUND_WINDOW)
  end

  def give_back_class
    case @reservation.paid_with
    when "package" then @reservation.user_class_package&.return_class!
    when "credit" then restore_credit
    when "payment" then create_credit
    when "manual" then nil # No se cobró nada, no hay nada que devolver.
    else give_back_legacy_class
    end
  end

  def create_credit
    ClassCredit.create!(user: @user, status: "unused")
  end

  def restore_credit
    credit = ClassCredit.lock.find_by(reservation: @reservation, status: "used")
    credit&.update!(status: "unused", used_at: nil, reservation: nil)
  end

  # -----------------------------------------
  # Reservas anteriores a paid_with: se deduce con qué se pagó.
  # -----------------------------------------
  def give_back_legacy_class
    if Transaction.class_payment.exists?(reference: @reservation)
      create_credit
    elsif ClassCredit.used.exists?(reservation: @reservation)
      restore_credit
    else
      legacy_package&.return_class!
    end
  end

  # El movimiento class_redeemed se creaba en la misma operación, justo después de su
  # reserva: es el primero que le sigue, sin otra reserva de la alumna en medio. Si no lo
  # hay, la reserva se agregó a mano y no se cobró.
  def legacy_package
    following = @reservation.created_at..(@reservation.created_at + 10.seconds)
    redeemed = Transaction.class_redeemed
                          .where(user: @user, reference_type: "UserClassPackage", created_at: following)
                          .order(:created_at)
                          .first
    return unless redeemed

    another_in_between = @user.reservations.where.not(id: @reservation.id)
                              .exists?(created_at: @reservation.created_at..redeemed.created_at)
    redeemed.reference unless another_in_between
  end
end
