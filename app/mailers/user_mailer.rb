class UserMailer < ApplicationMailer
  default from: ENV["GMAIL_USERNAME"]

  def password_reset(user)
    @user = user
    @token = user.reset_password_token
    mail(to: @user.email, subject: "Restablecer contraseña")
  end

  def reservation_confirmation(reservation)
    @user = reservation.user
    @reservation = reservation
    @class_session = reservation.class_session
    @class_space = reservation.class_space
    mail(to: @user.email, subject: "Confirmación de reserva - #{@class_session.name}")
  end

  # Pagó una clase, pero el lugar ya no estaba disponible y recibió un crédito.
  def payment_converted_to_credit(transaction)
    @user = transaction.user
    @class_session = ClassSession.find_by(id: transaction.reference_id) if transaction.reference_type == "ClassSession"
    mail(to: @user.email, subject: "Tu lugar ya no estaba disponible: te dejamos una clase a favor")
  end
end
