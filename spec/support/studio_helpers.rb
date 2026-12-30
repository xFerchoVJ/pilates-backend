# Atajos para armar clases, paquetes y sesiones en las pruebas de reglas de negocio.
module StudioHelpers
  def auth_headers(user)
    token = JwtService.encode({ sub: user.id, role: user.role }, exp: JwtService.access_exp.from_now)
    { "Authorization" => "Bearer #{token}" }
  end

  def json_body
    JSON.parse(response.body)
  end

  def student(**attributes) = create(:user, role: "user", **attributes)
  def admin_user = create(:user, role: "admin")

  def class_at(start_time, **attributes)
    create(:class_session, start_time: start_time, end_time: start_time + 1.hour, price: 200, **attributes)
  end

  def free_space(class_session)
    class_session.class_spaces.where(status: :available).first
  end

  def give_package(user, classes: 5, expires_at: 30.days.from_now, status: "active")
    class_package = create(:class_package, class_count: [ classes, 1 ].max, unlimited: false, status: true)
    create(:user_class_package, user: user, class_package: class_package, remaining_classes: classes,
                                status: status, purchased_at: Time.current, expires_at: expires_at)
  end

  def book(user, class_session, space: free_space(class_session))
    Reservations::CreateWithPaymentService.new(
      class_session_id: class_session.id, user: user, class_space_id: space&.id
    ).call
  end

  # Ejecuta los bloques en hilos con su propia conexión, para probar simultaneidad real.
  def run_together(*blocks)
    ready = Queue.new
    start = Queue.new
    threads = blocks.map do |block|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ready << true
          start.pop
          block.call
        end
      end
    end
    blocks.size.times { ready.pop }
    blocks.size.times { start << true }
    threads.map(&:value)
  end
end

RSpec.configure do |config|
  config.include StudioHelpers
  config.include ActiveSupport::Testing::TimeHelpers

  # Ninguna prueba debe mandar notificaciones ni correos reales.
  config.before do
    sent = double("envío a Expo", errors: [], receipt_ids: [])
    allow_any_instance_of(Exponent::Push::Client).to receive(:send_messages).and_return(sent)
    allow_any_instance_of(Exponent::Push::Client).to receive(:verify_deliveries).and_return(nil)
  end
end
