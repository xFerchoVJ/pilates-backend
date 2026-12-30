class ApplicationMailer < ActionMailer::Base
  default from: "from@example.com"
  layout "mailer"

  before_action { @studio = StudioSetting.current }
  around_deliver :deliver_once

  private

  # Aparta el evento antes de mandar el correo, para que un job repetido no lo duplique.
  # Si el envío falla (o se apaga el servidor a la mitad), queda libre para el reintento.
  def deliver_once
    return yield unless @event_key

    delivery = NotificationDelivery.claim(event_key: @event_key, user: @user, channel: "email")
    return unless delivery

    begin
      yield
      delivery.update!(status: "sent", sent_at: Time.current, title: message.subject)
    ensure
      delivery.retry_later!($!&.class) unless delivery.sent?
    end
  end
end
