# Valores por omisión para las pruebas que generan la documentación (rswag): sesión de
# administradora y parámetros opcionales vacíos. Cada prueba los cambia con `let`.
module SwaggerDefaults
  OPTIONAL_PARAMETERS = %i[
    page per_page search role gender date_from date_to has_injuries user_id status currency
    price_min price_max class_count_min class_count_max created_from created_to unlimited limited
    reservation_id used_from used_to only_new_users active_now lounge_design_id injury_type severity recovered
    transaction_type class_package_id remaining_classes_min remaining_classes_max purchased_from purchased_to
    refresh_token
  ].freeze

  OPTIONAL_PARAMETERS.each { |name| define_method(name) { nil } }

  def swagger_admin
    @swagger_admin ||= create(:user, role: "admin")
  end

  def Authorization
    auth_headers(swagger_admin)["Authorization"]
  end
end

RSpec.configure do |config|
  config.include SwaggerDefaults, type: :request
end
