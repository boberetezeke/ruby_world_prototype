class Obj::Changes
  attr_reader :changes, :history
  def initialize
    reset
  end

  def reset
    @changes = {}
    @history = []
  end

  def size
    @changes.size
  end

  def add(change)
    @history << change
    return if change.old_value == change.new_value

    last_change = @changes[change.sym]
    if last_change
      if last_change.old_value == change.new_value
        @changes.delete(change.sym)
      else
        @changes[change.sym] = Obj::Change.new(change.sym, last_change.old_value, change.new_value)
      end
    else
      @changes[change.sym] = change
    end
  end

  def for_sym(sym)
    @changes[sym]
  end

  def empty?
    @changes.empty?
  end

  def ==(other)
    return false unless other.is_a?(self.class)

    @changes.to_a.all?{ |k, v| other.for_sym(k) == v}
  end

  def to_s
    @changes.map{ |k, v| "#{k}: #{v.old_value} -> #{v.new_value}" }.join(", ")
  end
end