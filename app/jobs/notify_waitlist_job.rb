# Avisa a la lista de espera que se liberó un lugar. A cada persona se le avisa una vez.
class NotifyWaitlistJob
  include Sidekiq::Job
  # Pasadas unas horas el lugar libre ya no es noticia.
  sidekiq_options retry: 5

  def perform(class_session_id)
    entries = ClassWaitlistNotification.where(class_session_id: class_session_id, notified_at: nil)
    failures = entries.order(:id).ids.filter_map { |id| notify(id) }
    raise failures.first if failures.any?
  end

  private

  # Regresa el error si no salió, para seguir con las demás y reintentar al final.
  def notify(entry_id)
    entry = ClassWaitlistNotification.includes(:user).find_by(id: entry_id, notified_at: nil)
    class_session = entry && ClassSession.active.find_by(id: entry.class_session_id, start_time: Time.current..)
    return if class_session.nil? || class_session.full?
    return if class_session.reservations.active.exists?(user_id: entry.user_id)

    sent = Notifications::PushNotificationsService.new(
      user: entry.user,
      event_key: "waitlist:#{entry.id}",
      title: "¡Un lugar se liberó!",
      body: "Hay un lugar disponible en #{class_session.name}, el #{I18n.l(class_session.start_time.to_date, format: :short_day, locale: :es)} " \
            "#{class_session.clock_text} ¡Reserva antes de que se acabe!",
      data: { type: "waitlist", class_session_id: class_session.id }
    ).call
    entry.update!(notified_at: Time.current) if sent
    nil
  rescue Notifications::ExpoClient::NotSentError => e
    e
  end
end
