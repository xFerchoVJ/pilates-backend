class ClassSessionPolicy < ApplicationPolicy
  def index?
    user&.admin? || user&.instructor? || user&.user?
  end

  def show?
    user&.admin? || user&.instructor? || user&.user?
  end

  def create?
    user&.admin? || user&.instructor?
  end

  # Cada instructora solo cambia o elimina las clases que ella da.
  def update?
    user&.admin? || (user&.instructor? && record.instructor_id == user.id)
  end

  def destroy?
    update?
  end

  def create_recurring?
    user&.admin?
  end
end
