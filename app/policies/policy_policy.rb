# frozen_string_literal: true

class PolicyPolicy < ApplicationPolicy
  # A draft can say something wildly wrong about how someone votes, so only the staff working on it can see it
  def show?
    record.published? || drafts?
  end

  def drafts?
    !!user&.staff?
  end

  def create?
    user&.staff?
  end

  def update?
    user&.staff?
  end

  # NOTE: Up to Pundit v2.3.1, the inheritance was declared as
  # `Scope < Scope` rather than `Scope < ApplicationPolicy::Scope`.
  # In most cases the behavior will be identical, but if updating existing
  # code, beware of possible changes to the ancestors:
  # https://gist.github.com/Burgestrand/4b4bc22f31c8a95c425fc0e30d7ef1f5

  class Scope < ApplicationPolicy::Scope
    def resolve
      user&.staff? ? scope.all : scope.published
    end
  end
end
