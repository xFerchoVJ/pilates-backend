# Elimina una cuenta sin borrar el historial del estudio: quita los datos personales y
# conserva ventas, paquetes, reservas y asistencias, que ya no identifican a nadie.
class Users::AnonymizeService
  def initialize(user:, requested_by: nil)
    @user = user
    @requested_by = requested_by
  end

  def call
    failure = nil
    User.transaction do
      @user.lock!
      if @user.class_sessions.active.where(end_time: Time.current..).exists?
        failure = "Tiene clases programadas como instructora. Reasígnalas antes de eliminar la cuenta."
      elsif !@user.deleted?
        cancel_upcoming_reservations
        remove_personal_records
        remove_email_from_transactions
        clear_personal_data
      end
    end
    return { success: false, message: failure } if failure

    @user.profile_picture.purge_later if @user.profile_picture.attached?
    { success: true }
  end

  private

  def cancel_upcoming_reservations
    @user.reservations.active.joins(:class_session)
         .where(class_sessions: { start_time: Time.current.. })
         .find_each { |reservation| reservation.cancel!(by: @requested_by) }
  end

  def remove_personal_records
    @user.injuries.destroy_all
    @user.devices.destroy_all
    @user.class_waitlist_notifications.destroy_all
    @user.refresh_token_users.delete_all
  end

  # Los movimientos internos anteriores usaban el correo como parte del identificador.
  def remove_email_from_transactions
    @user.transactions.where(transaction_type: %w[class_redeemed class_credit_used])
         .where("strpos(payment_intent_id, ?) > 0", @user.email.to_s)
         .find_each { |transaction| transaction.update_columns(payment_intent_id: "movimiento-#{transaction.id}") }
  end

  def clear_personal_data
    @user.assign_attributes(
      name: "Cuenta eliminada", last_name: "", phone: "", email: "eliminada-#{@user.id}@cuenta.invalid",
      gender: nil, birthdate: nil, has_injuries: "no", password_digest: nil, provider: nil, uid: nil,
      google_email_verified: nil, reset_password_token: nil, reset_password_sent_at: nil, deleted_at: Time.current
    )
    @user.save!(validate: false)
  end
end
