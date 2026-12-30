FactoryBot.define do
  factory :class_credit do
    user { create(:user) }
    reservation { nil }
    status { "unused" }
    used_at { nil }
  end
end
