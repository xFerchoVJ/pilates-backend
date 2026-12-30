# Datos del estudio que se muestran en la web, la app y los correos. Hay un solo registro
# y lo editan las administradoras: ningún otro lugar debe tenerlos escritos a mano.
class StudioSetting < ApplicationRecord
  DEFAULTS = {
    phone: "+52 312 444 1727",
    email: "luumws@gmail.com",
    address: "Marie Curie 299, Residencial Romanza",
    city: "Colima, Col.",
    instagram_url: "https://www.instagram.com/luumws",
    maps_embed_url: "https://www.google.com/maps/embed?pb=!1m18!1m12!1m3!1d3765.831924534446!2d-103.71186286211015!3d19.28967399973107!2m3!1f0!2f0!3f0!3m2!1i1024!2i768!4f13.1!3m3!1m2!1s0x84255b0ce81c0eab%3A0x21d5c557342d416b!2sResidencial%20Romanza!5e0!3m2!1ses-419!2smx!4v1761872856174!5m2!1ses-419!2smx"
  }.freeze
  # De lunes a domingo, con 0 = domingo como en el resto del sistema.
  WEEK = [ 1, 2, 3, 4, 5, 6, 0 ].freeze
  CLOCK = /\A([01]\d|2[0-3]):[0-5]\d\z/

  belongs_to :updated_by, class_name: "User", optional: true

  normalizes :phone, :whatsapp, :address, :city, :instagram_url, with: ->(value) { value.strip.presence }
  normalizes :email, with: ->(value) { value.strip.downcase }
  # Google Maps entrega el <iframe> completo; solo interesa su dirección.
  normalizes :maps_embed_url, with: ->(value) { (value[/src="([^"]+)"/, 1] || value).strip.presence }

  validates :address, :city, presence: { message: "es obligatorio" }
  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP, message: "no es un correo válido" }
  validates :instagram_url, format: { with: %r{\Ahttps://(www\.)?instagram\.com/\S+\z}, message: "debe empezar con https://www.instagram.com/" }, allow_nil: true
  validates :maps_embed_url, format: { with: %r{\Ahttps://www\.google\.com/maps/embed\?\S+\z}, message: "debe ser el enlace para insertar un mapa de Google" }, allow_nil: true
  validate :phones_have_ten_digits
  validate :opening_hours_make_sense

  def self.current
    first || new(DEFAULTS)
  end

  def phone_url = "tel:+#{self.class.international(phone)}"
  def whatsapp_url = whatsapp && "https://wa.me/#{self.class.international(whatsapp)}"

  # Horario listo para mostrarse, con los días iguales juntos:
  # [{ days: "Lunes a viernes", hours: "7:00 a.m. a 9:00 p.m." }]. Vacío si no se ha definido.
  def opening_hours_text
    return [] if opening_hours.blank?

    WEEK.chunk_while { |day, following| hours_on(day) == hours_on(following) }
        .map { |days| { days: days_text(days), hours: hours_text(hours_on(days.first)) } }
  end

  # Dígitos con lada de país; un número de 10 dígitos es de México.
  def self.international(number)
    digits = number.to_s.gsub(/\D/, "")
    digits.length == 10 ? "52#{digits}" : digits
  end

  def opening_hours=(value)
    hours = Array(value).map { |range| range.to_h.stringify_keys.slice("day", "opens", "closes") }
    super(hours.sort_by { |range| [ WEEK.index(range["day"]) || WEEK.size, range["opens"].to_s ] })
  end

  private

  def hours_on(day)
    opening_hours.select { |range| range["day"] == day }.map { |range| range.values_at("opens", "closes") }
  end

  def days_text(days)
    first, last = days.values_at(0, -1).map { |day| I18n.t("date.day_names", locale: :es)[day] }
    return first.capitalize if days.one?

    "#{first} #{days.size == 2 ? 'y' : 'a'} #{last}".capitalize
  end

  def hours_text(ranges)
    return "Cerrado" if ranges.empty?

    ranges.map { |range| range.map { |clock| clock_text(clock) }.join(" a ") }.join(" y ")
  end

  def clock_text(clock)
    I18n.l(Time.zone.parse(clock), format: :clock, locale: :es)
  end

  def phones_have_ten_digits
    errors.add(:phone, "debe tener 10 dígitos") unless valid_phone?(phone)
    errors.add(:whatsapp, "debe tener 10 dígitos") unless whatsapp.nil? || valid_phone?(whatsapp)
  end

  # Con o sin lada de país.
  def valid_phone?(number)
    number.to_s.match?(/\A[\d\s()+-]+\z/) && self.class.international(number).length.between?(12, 13)
  end

  def opening_hours_make_sense
    if opening_hours.any? { |range| !valid_range?(range) }
      errors.add(:opening_hours, "tiene un día u hora incompleto, o una hora de cierre anterior a la de apertura")
    elsif WEEK.any? { |day| hours_on(day).each_cons(2).any? { |earlier, later| later.first < earlier.last } }
      errors.add(:opening_hours, "tiene dos horarios encimados el mismo día")
    end
  end

  def valid_range?(range)
    opens, closes = range.values_at("opens", "closes")
    WEEK.include?(range["day"]) && [ opens, closes ].all? { |clock| clock.to_s.match?(CLOCK) } && opens < closes
  end
end
