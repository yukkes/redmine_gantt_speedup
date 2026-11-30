# frozen_string_literal: true

module GanttSpeedup
  THREAD_KEY = :gantt_speedup_disabled

  def self.apply_patches
    # FixedIssuesExtension is defined in app/models/version.rb, so it does not
    # exist until Version is loaded. Take it from the association instead.
    fixed_issues_extension = Version.reflect_on_association(:fixed_issues).options[:extend]
    prepend_once(Array(fixed_issues_extension).first, FixedIssuesExtensionPatch)
    prepend_once(Redmine::Helpers::Gantt, GanttPatch)
    prepend_once(Redmine::Helpers::Gantt.singleton_class, GanttPatch::ClassMethods)
    prepend_once(Issue, IssuePatch)
  end

  def self.prepend_once(target, patch)
    target.prepend(patch) unless target <= patch
  end

  # False inside GanttSpeedup.without. The patches then run core's code as is.
  def self.enabled?
    !Thread.current[THREAD_KEY]
  end

  # Runs the block with the patches turned off (used by the tests to compare
  # the results with core).
  def self.without
    previous = Thread.current[THREAD_KEY]
    Thread.current[THREAD_KEY] = true
    yield
  ensure
    Thread.current[THREAD_KEY] = previous
  end

  # Sets @total_estimated_hours on the parent issues with one grouped query.
  # Same as Issue#total_estimated_hours: the sum of the visible issues in the
  # subtree (self_and_descendants.visible.sum(:estimated_hours)).
  def self.preload_total_estimated_hours(issues)
    parents = issues.reject { |i| i.leaf? || i.instance_variable_get(:@total_estimated_hours) }
    parents.each_slice(1000) do |slice|
      totals = subtree_estimated_hours(slice.map(&:id))
      slice.each do |issue|
        issue.instance_variable_set(:@total_estimated_hours, totals[issue.id] || 0)
      end
    end
  end

  def self.subtree_estimated_hours(parent_ids)
    t = Issue.table_name
    Issue.visible
         .joins("INNER JOIN #{t} gantt_speedup_parents " \
                "ON gantt_speedup_parents.root_id = #{t}.root_id " \
                "AND #{t}.lft >= gantt_speedup_parents.lft " \
                "AND #{t}.rgt <= gantt_speedup_parents.rgt")
         .where(gantt_speedup_parents: { id: parent_ids })
         .group('gantt_speedup_parents.id')
         .sum(:estimated_hours)
  end

  # Loads the children of the parent issues with one query, for
  # IssuePatch#children.
  def self.preload_children(issues)
    parents = issues.reject(&:leaf?)
    return if parents.empty?

    children = Issue.where(parent_id: parents.map(&:id)).order(:lft).group_by(&:parent_id)
    parents.each { |p| p.instance_variable_set(:@gantt_speedup_children, children[p.id] || []) }
  end
end
