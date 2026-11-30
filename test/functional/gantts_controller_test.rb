# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)

class GanttSpeedupGanttsControllerTest < Redmine::ControllerTest
  tests GanttsController
  include GanttSpeedupTestHelper

  fixtures(*GANTT_FIXTURES)

  def setup
    @version = create_version_with_issue_tree
  end

  def test_gantt_html_is_the_same_as_core
    [nil, 1, 2].each do |user_id|
      @request.session[:user_id] = user_id
      params = { project_id: 1, set_filter: 1, f: ['status_id'], op: { status_id: '*' } }
      render_body(params) # updates the recently used projects before comparing
      expected = GanttSpeedup.without { render_body(params) }
      actual = render_body(params)

      assert_includes actual, 'issue-subject'
      assert_equal expected, actual, "user #{user_id.inspect}"
    end
  end

  def test_gantt_runs_fewer_queries
    @request.session[:user_id] = 1
    params = { project_id: 1, set_filter: 1, f: ['status_id'], op: { status_id: '*' } }

    core = GanttSpeedup.without { count_queries { render_body(params) } }
    patched = count_queries { render_body(params) }

    assert_operator patched, :<, core
  end

  def test_roadmap_html_is_the_same_as_core
    @controller = VersionsController.new
    [nil, 1, 2].each do |user_id|
      @request.session[:user_id] = user_id
      params = { project_id: 1, completed: 1 }
      render_body(params, :index) # updates the recently used projects before comparing
      expected = GanttSpeedup.without { render_body(params, :index) }
      actual = render_body(params, :index)

      assert_includes actual, @version.name
      assert_equal expected, actual, "user #{user_id.inspect}"
    end
  end

  private

  def render_body(params, action = :show)
    get action, params: params
    assert_response :success
    # Form names have a random suffix in Redmine 7.
    response.body.gsub(/name="([a-z_]+)-[0-9a-f]{8}"/, 'name="\1"')
  end
end
