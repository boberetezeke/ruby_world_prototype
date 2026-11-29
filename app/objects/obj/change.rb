class Obj::Change < Obj
  def initialize(sym, old_value, new_value, time: Time.now, git_commit: nil)
    super(:change, {sym: sym, change_type: :simple, old_value: old_value, new_value: new_value, time: time, git_commit: git_commit}, track_changes: false)
  end

  def to_s
    "Change(sym: #{@attrs[:sym]}, old_value: #{@attrs[:old_value]}, new_value: #{@attrs[:new_value]}, change_type: #{@attrs[:change_type]}, time: #{@attrs[:time]}, git_commit: #{@attrs[:git_commit]})"
  end
end