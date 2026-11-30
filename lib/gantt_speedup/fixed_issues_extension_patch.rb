# frozen_string_literal: true

module GanttSpeedup
  # Speeds up Version#completed_percent / #closed_percent / #behind_schedule?.
  #
  # Core computes the progress from every issue of the version. For each parent
  # issue, Issue#total_estimated_hours runs one SUM query, and
  # issues_progress(open) reloads the issues through `open(open)`, which drops
  # the memoized totals. A version with many parent issues therefore runs the
  # same SUM several times per row on the gantt chart and the roadmap.
  #
  # This patch loads the issues once, gets the totals of all parent issues in
  # one grouped query, and filters open/closed issues in memory. The result is
  # the same as core.
  module FixedIssuesExtensionPatch
    def estimated_average
      gantt_speedup_preload_totals if @estimated_average.nil? && GanttSpeedup.enabled?
      super
    end

    def issues_progress(open)
      return super unless GanttSpeedup.enabled?

      @issues_progress ||= {}
      @issues_progress[open] ||= begin
        gantt_speedup_preload_totals
        progress = 0
        issues_count = open_count + closed_count
        if issues_count > 0
          # Same as core's `self.open(open)`: an INNER JOIN on the status.
          done = to_a.select { |c| c.status && c.status.is_closed? == !open }.sum do |c|
            estimated = c.total_estimated_hours.to_f
            estimated = estimated_average unless estimated > 0.0
            ratio = open ? (c.done_ratio || 0) : 100
            estimated * ratio
          end
          progress = done / (estimated_average * issues_count)
        end
        progress
      end
    end

    private

    def gantt_speedup_preload_totals
      return if @gantt_speedup_preloaded

      @gantt_speedup_preloaded = true
      records = to_a
      ActiveRecord::Associations::Preloader.new(records: records, associations: :status).call
      GanttSpeedup.preload_total_estimated_hours(records)
    end
  end
end
