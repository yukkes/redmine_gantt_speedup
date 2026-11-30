# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class GanttPatchTest < ActiveSupport::TestCase
  include GanttSpeedupTestHelper

  fixtures(*GANTT_FIXTURES)

  def setup
    User.current = User.find(1)
    @version = create_version_with_issue_tree
  end

  def test_sort_issues_is_the_same_as_core
    # Includes issues whose parent is not in the list.
    issues = Issue.where(project_id: [1, 5]).order(:id).to_a.reject { |i| i.subject == 'mid' }

    expected = GanttSpeedup.without { Redmine::Helpers::Gantt.sort_issues!(issues.map { |i| Issue.find(i.id) }) }
    actual = Redmine::Helpers::Gantt.sort_issues!(issues.map { |i| Issue.find(i.id) })

    assert_equal expected.map(&:id), actual.map(&:id)
  end

  def test_sort_issues_loads_ancestors_per_level
    issues = Issue.where(fixed_version_id: @version.id).to_a
    queries = count_queries { Redmine::Helpers::Gantt.sort_issues!(issues) }

    assert_operator queries, :<=, 2 # one per missing level of ancestors
  end

  def test_children_of_gantt_issues_are_loaded_once
    gantt = Redmine::Helpers::Gantt.new(project: Project.find(1), month: Date.current.month,
                                        year: Date.current.year, months: 3)
    gantt.query = IssueQuery.new(name: '_', project: Project.find(1))
    parents = gantt.issues.reject(&:leaf?)

    assert_predicate parents, :any?
    parents.each do |parent|
      expected = Issue.where(parent_id: parent.id).order(:lft).map(&:id)

      queries = count_queries { assert_equal expected, parent.children.map(&:id) }

      assert_equal 0, queries
    end
  end

  def test_children_can_still_be_chained
    gantt = Redmine::Helpers::Gantt.new(project: Project.find(1))
    gantt.query = IssueQuery.new(name: '_', project: Project.find(1))
    parent = gantt.issues.find { |i| i.subject == 'mid' }

    assert_equal Issue.where(parent_id: parent.id).open.order(:lft).map(&:id), parent.children.open.map(&:id)
    assert_equal Issue.where(parent_id: parent.id).count, parent.children.count
  end
end
