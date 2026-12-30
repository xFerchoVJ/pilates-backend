namespace :devices do
  desc "Unifica el formato de los tokens y quita teléfonos repetidos. Solo muestra qué haría; con APPLY=true lo aplica"
  task normalize_tokens: :environment do
    apply = ENV["APPLY"] == "true"
    groups = Device.order(updated_at: :desc).to_a.group_by { |device| Device.bare_token(device.expo_push_token) }
    pending = groups.select { |token, devices| devices.many? || devices.first.expo_push_token != token }

    # Se queda la cuenta que lo registró al último.
    pending.each { |token, devices| Device.register!(user: devices.first.user, token: token) } if apply

    repeated = pending.values.sum { |devices| devices.size - 1 }
    puts "#{apply ? 'Corregidos' : 'Por corregir'}: #{pending.size} teléfonos, #{repeated} registros repetidos de #{Device.count}."
    puts "No se cambió nada. Para aplicarlo: APPLY=true" unless apply
  end
end
