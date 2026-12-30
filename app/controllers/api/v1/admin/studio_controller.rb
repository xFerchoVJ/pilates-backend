class Api::V1::Admin::StudioController < ApplicationController
  before_action :authenticate_user!

  def update
    studio = StudioSetting.current
    authorize studio
    if studio.update(studio_params.merge(updated_by: @current_user))
      render json: studio, serializer: Api::V1::StudioSettingSerializer
    else
      render json: studio.errors, status: :unprocessable_entity
    end
  end

  private

  def studio_params
    params.require(:studio).permit(:phone, :whatsapp, :email, :address, :city, :maps_embed_url, :instagram_url,
                                   opening_hours: %i[day opens closes])
  end
end
