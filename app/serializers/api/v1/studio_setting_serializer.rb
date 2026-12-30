class Api::V1::StudioSettingSerializer < ActiveModel::Serializer
  attributes :phone, :phone_url, :whatsapp, :whatsapp_url, :email, :address, :city, :maps_embed_url,
             :instagram_url, :opening_hours, :opening_hours_text, :updated_at
end
