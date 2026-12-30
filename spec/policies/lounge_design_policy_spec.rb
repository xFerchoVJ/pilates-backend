require "rails_helper"

RSpec.describe LoungeDesignPolicy do
  %i[index? show? create? update? destroy?].each do |action|
    it "#{action} es solo de administradoras" do
      allowed = %w[admin instructor user].select do |role|
        described_class.new(build(:user, role: role), LoungeDesign.new).public_send(action)
      end
      expect(allowed).to eq([ "admin" ])
    end
  end
end
