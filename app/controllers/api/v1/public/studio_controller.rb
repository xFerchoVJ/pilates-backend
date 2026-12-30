class Api::V1::Public::StudioController < ApplicationController
  def show
    render json: StudioSetting.current, serializer: Api::V1::StudioSettingSerializer
  end
end
