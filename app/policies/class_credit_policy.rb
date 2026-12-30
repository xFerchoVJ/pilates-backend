class ClassCreditPolicy < ApplicationPolicy
  def index?
    user&.admin? || user&.user?
  end

  def show?
    user&.admin? || user&.id == record.user_id
  end

  def create?
    user&.admin?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      user&.admin? ? scope.all : scope.where(user_id: user&.id)
    end
  end
end
