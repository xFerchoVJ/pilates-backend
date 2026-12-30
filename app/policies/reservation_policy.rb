class ReservationPolicy < ApplicationPolicy
  def index?
    user&.admin? || user&.instructor? || user&.user?
  end

  def show?
    user&.admin? || user&.instructor? || record.user_id == user&.id
  end

  # Alta manual desde el panel: no cobra, por eso es solo de administradoras. Las alumnas
  # reservan con create_with_payment.
  def create?
    user&.admin?
  end

  def update?
    user&.admin?
  end

  def destroy?
    user&.admin? || record.user_id == user&.id
  end

  def create_with_payment?
    user.present?
  end

  def confirm_payment?
    user.present?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      user&.admin? ? scope.all : scope.where(user_id: user&.id)
    end
  end
end
