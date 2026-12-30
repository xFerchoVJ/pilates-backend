class UserMailer < ApplicationMailer
  default from: ENV["GMAIL_USERNAME"]

  def password_reset(user)
    @user = user
    @token = user.reset_password_token
    @event_key = "password_reset:#{user.reset_password_sent_at&.to_f}"
    mail(to: @user.email, subject: "Restablecer contraseña")
  end

  def reservation_confirmation(reservation)
    @user = reservation.user
    @reservation = reservation
    @class_session = reservation.class_session
    @class_space = reservation.class_space
    # Se canceló, o se cerró la clase, mientras el correo esperaba su turno.
    return if !reservation.status? || @class_session.closed?

    @event_key = "reservation_confirmation:#{reservation.id}"
    mail(to: @user.email, subject: "Confirmación de reserva - #{@class_session.name}")
  end

  # Pagó una clase, pero el lugar ya no estaba disponible y recibió un crédito.
  def payment_converted_to_credit(transaction)
    @user = transaction.user
    @class_session = ClassSession.find_by(id: transaction.reference_id) if transaction.reference_type == "ClassSession"
    @event_key = "payment_converted_to_credit:#{transaction.id}"
    mail(to: @user.email, subject: "Tu lugar ya no estaba disponible: te dejamos una clase a favor")
  end
end
