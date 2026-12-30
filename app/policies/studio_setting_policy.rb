class StudioSettingPolicy < ApplicationPolicy
  def update?
    user&.admin?
  end
end
