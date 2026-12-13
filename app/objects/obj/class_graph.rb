class Obj::Node
  attr_reader :dependencies, :depend_upons, :klass
  def initialize(klass)
    @klass = klass
    @dependencies = []
    @depend_upons = []
  end
end

class Obj::ClassGraph
  def initialize
    @nodes = {}
    Obj.classes.each do |type_sym, klass|
      build_graph(klass)
    end
  end

  def build_graph(klass)
    return @nodes[klass] if @nodes[klass]
    node = @nodes[klass] ||= Obj::Node.new(klass)
    klass.relationships.each do |key, relationship|
      if relationship.rel_type == :belongs_to
        if relationship.polymorphic
          relationship.poly_classes.each do |poly_class|
            dependency = build_graph(Obj.classes[poly_class])
            node.dependencies << dependency
            dependency.depend_upons << node
          end
        else
          dependency = build_graph(Obj.classes[relationship.target_type_sym])
          node.dependencies << dependency
          dependency.depend_upons << node
        end
      end
    end
    node
  end

  # def in_dependency_order(&block)
  #   @visits = []
  #   independent_classes.each do |klass|
  #     add_visits(klass)
  #   end
  #
  #   @visits
  # end
  #
  # def add_visits(klass)
  #   return if @visits.include?(klass)
  #   @visits.push(klass)
  #   @nodes[klass].depend_upons.each do |dep_node|
  #     add_visits(dep_node.klass)
  #   end
  # end

  def in_dependency_order(&block)
    queue = independent_classes
    visited = {}
    visits = []
    index = 0

    while index < queue.length
      klass = queue[index]
      index += 1
      next if visited[klass]

      visited[klass] = true
      visits << klass

      @nodes[klass].depend_upons.each do |node|
        queue << node.klass unless visited[node.klass]
      end
    end

    visits
  end

  def independent_classes
    @nodes.select { |klass, node| node.dependencies.empty? }.keys
  end
end