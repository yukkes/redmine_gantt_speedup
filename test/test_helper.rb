# frozen_string_literal: true

# Suppress warnings
$VERBOSE = false

# Load the Redmine helper
require File.expand_path("#{File.dirname(__FILE__)}/../../../test/test_helper")

Rails.logger.level = :warn

module GanttSpeedupTestHelper
  GANTT_FIXTURES = %i[
    projects users email_addresses user_preferences roles members member_roles
    issues issue_statuses issue_relations trackers projects_trackers enabled_modules
    versions enumerations workflows journals journal_details
    custom_fields custom_values custom_fields_projects custom_fields_trackers
    queries
  ].freeze

  # A version of project 1 with a tree of parent issues, closed issues,
  # issues without an estimate, and a child in the private project 5 that
  # only some users can see.
  def create_version_with_issue_tree
    project = Project.find(1)
    version = Version.generate!(project: project, effective_date: 20.days.from_now.to_date)
    closed = IssueStatus.where(is_closed: true).first
    today = Date.current
    issue = lambda do |attrs|
      Issue.generate!({ project: project, start_date: today - 10, due_date: today + 10 }.merge(attrs))
    end

    root = issue.call(subject: 'root', fixed_version: version)
    mid = issue.call(subject: 'mid', parent_issue_id: root.id, fixed_version: version, estimated_hours: 4,
                     done_ratio: 30)
    issue.call(subject: 'leaf in version', parent_issue_id: mid.id, fixed_version: version, estimated_hours: 3,
               done_ratio: 50)
    issue.call(subject: 'leaf outside version', parent_issue_id: mid.id, estimated_hours: 5)
    issue.call(subject: 'private child', project_id: 5, parent_issue_id: root.id, estimated_hours: 7)
    issue.call(subject: 'no estimate', fixed_version: version, done_ratio: 80)
    closed_parent = issue.call(subject: 'closed parent', fixed_version: version)
    child = issue.call(subject: 'closed child', parent_issue_id: closed_parent.id, estimated_hours: 2)
    child.update!(status: closed)
    closed_parent.reload.update!(status: closed)
    version.reload
  end

  def users_to_compare
    [User.anonymous, User.find(1), User.find(2), User.find(3)]
  end

  # Number of SQL queries (cache hits and schema queries excluded) run by the
  # block, optionally only those matching the pattern.
  def count_queries(pattern = nil, &block)
    count = 0
    callback = lambda do |*, payload|
      next if payload[:cached] || payload[:name] == 'SCHEMA'

      count += 1 if pattern.nil? || payload[:sql].match?(pattern)
    end
    ActiveSupport::Notifications.subscribed(callback, 'sql.active_record', &block)
    count
  end
end
