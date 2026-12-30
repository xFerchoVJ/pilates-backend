require "rails_helper"
require "rake"

RSpec.describe "devices:normalize_tokens" do
  before(:all) { Rails.application.load_tasks if Rake::Task.tasks.none? { |task| task.name == "devices:normalize_tokens" } }

  let(:latest) { student }

  before do
    now = Time.current
    [ [ student, "ExponentPushToken[a]", 2.days.ago ], [ latest, "a", 1.day.ago ], [ latest, "ExponentPushToken[b]", now ], [ latest, "c", now ] ]
      .each { |user, token, at| Device.insert!({ user_id: user.id, expo_push_token: token, created_at: at, updated_at: at }) }
  end

  def run(apply: nil)
    stub_const("ENV", ENV.to_h.merge("APPLY" => apply))
    task = Rake::Task["devices:normalize_tokens"]
    task.reenable
    task.invoke
  end

  it "por omisión solo dice qué haría" do
    expect { run }.to output(/Por corregir: 2 teléfonos, 1 registros repetidos de 4.*No se cambió nada/m).to_stdout
    expect(Device.count).to eq(4)
  end

  it "deja un registro por teléfono, con la última cuenta, y se puede repetir" do
    expect { run(apply: "true") }.to output(/Corregidos: 2/).to_stdout
    expect(Device.pluck(:user_id, :expo_push_token)).to contain_exactly([ latest.id, "a" ], [ latest.id, "b" ], [ latest.id, "c" ])
    expect { run(apply: "true") }.to output(/Corregidos: 0/).to_stdout
  end
end
