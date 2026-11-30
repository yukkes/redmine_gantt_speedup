# frozen_string_literal: true

module GanttSpeedup
  # Removes the per-issue queries of Redmine::Helpers::Gantt.
  module GanttPatch
    # The subject of a parent issue checks `object.children`, which runs one
    # query per parent issue (and again for each pass: subjects, lines,
    # columns). Load the children of all parent issues in one query; see
    # IssuePatch#children.
    def issues
      return super if @issues || !GanttSpeedup.enabled?

      super.tap { |list| GanttSpeedup.preload_children(list) }
    end

    module ClassMethods
      # Core's sort_issue_logic walks up with `issue.parent`, one query per
      # level and per issue. Load the missing ancestors level by level instead.
      # The sort keys are the same as core.
      def sort_issues!(issues)
        return super unless GanttSpeedup.enabled?

        by_id = gantt_speedup_with_ancestors(issues)
        julian_date = Date.new
        issues.sort_by! do |issue|
          keys = []
          current = issue
          while current
            keys.unshift([current.start_date || julian_date, current.id])
            current = current.parent_id && by_id[current.parent_id]
          end
          keys
        end
      end

      private

      def gantt_speedup_with_ancestors(issues)
        by_id = issues.index_by(&:id)
        tried = Set.new(by_id.keys)
        loop do
          missing = by_id.values.filter_map(&:parent_id).uniq.reject { |id| tried.include?(id) }
          break if missing.empty?

          tried.merge(missing)
          # Not find_each: batches bypass the query cache, and the chart sorts
          # the same issues again for each version and each pass.
          by_id.merge!(Issue.where(id: missing).index_by(&:id))
        end
        by_id
      end
    end
  end
end
