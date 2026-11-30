# frozen_string_literal: true

module GanttSpeedup
  # Issue#children (Redmine::NestedSet::Traversing) returns a new relation and
  # runs a query each time. For the issues of a gantt chart, GanttPatch#issues
  # has already loaded the children; return the same relation, already loaded
  # with them. Chaining (e.g. `children.open`) builds a new relation and
  # queries as usual.
  module IssuePatch
    def children
      relation = super
      rows = @gantt_speedup_children
      return relation unless rows && GanttSpeedup.enabled? && relation.respond_to?(:load_records, true)

      relation.send(:load_records, rows)
      relation
    end

    def reload(*)
      @gantt_speedup_children = nil
      super
    end
  end
end
