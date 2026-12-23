class Obj::Id
  # id_type: :in_memory or :in_db
  def initialize(id_type: :in_memory)
    @id_type = id_type == :in_memory ? 'mem' : 'db'
    @base_id = SecureRandom.hex
    @time = Time.now
  end

  def self.from_string(str)
    parts = str.split('--')
    raise "invalid id string: #{str}" unless parts.length == 3

    @id_type = parts[0] == 'mem' ? :in_memory : :in_db
    @base_id = parts[1]
    @time = Time.parse(parts[2])
  end

  def time_str
    @time_str ||= @time.strftime('%Y-%m-%d-%H:%M:%S.%L')
  end

  def to_s
    @str ||= "#{@id_type}--#{@base_id}--#{time_str}"
  end

  def ==(other)
    other.is_a?(Obj::Id) && self.to_s == other.to_s
  end

  def eql?(other)
    self == other
  end

  def hash
    to_s.hash
  end
end