# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class VersionProgressTest < ActiveSupport::TestCase
  include GanttSpeedupTestHelper

  fixtures(*GANTT_FIXTURES)

  def setup
    User.current = nil
    @version = create_version_with_issue_tree
  end

  def test_progress_is_the_same_as_core_for_each_user
    users_to_compare.each do |user|
      User.current = user
      expected = GanttSpeedup.without { progress(Version.find(@version.id)) }
      actual = progress(Version.find(@version.id))

      expected.zip(actual).each do |e, a|
        if e.is_a?(Float)
          assert_in_delta e, a, 1e-9, "user #{user.login.presence || 'anonymous'}"
        else
          assert_equal e, a, "user #{user.login.presence || 'anonymous'}"
        end
      end
    end
  end

  def test_progress_is_not_trivial
    User.current = User.find(1)
    percent = Version.find(@version.id).completed_percent

    assert_operator percent, :>, 0
    assert_operator percent, :<, 100
  end

  def test_sums_the_parent_issues_with_one_query_per_relation
    User.current = User.find(1)
    sum = /SUM\(.*estimated_hours/i

    core = GanttSpeedup.without { count_queries(sum) { progress(Version.find(@version.id)) } }
    patched = count_queries(sum) { progress(Version.find(@version.id)) }

    assert_operator core, :>, 2
    assert_equal 2, patched # fixed_issues and visible_fixed_issues
  end

  private

  def progress(version)
    [
      version.completed_percent, version.closed_percent, version.behind_schedule?,
      version.visible_fixed_issues.completed_percent, version.visible_fixed_issues.closed_percent
    ]
  end
end
