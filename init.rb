# frozen_string_literal: true

require 'redmine'

Redmine::Plugin.register :redmine_gantt_speedup do
  name 'Redmine Gantt Speedup'
  author 'yukkes'
  description 'Removes the N+1 queries of the gantt chart and the roadmap ' \
              '(version progress, issue sorting, child issues). The output is the same as core.'
  version '0.1.0'
  url 'https://github.com/yukkes/redmine_gantt_speedup'
  author_url 'https://github.com/yukkes'
  requires_redmine version_or_higher: '6.0.0'
end

base = File.dirname(__FILE__)
require File.join(base, 'lib', 'gantt_speedup')
require File.join(base, 'lib', 'gantt_speedup', 'fixed_issues_extension_patch')
require File.join(base, 'lib', 'gantt_speedup', 'gantt_patch')
require File.join(base, 'lib', 'gantt_speedup', 'issue_patch')

# Redmine runs each plugin's init.rb from a to_prepare callback, so the
# patches are applied once per (re)load of the application classes.
GanttSpeedup.apply_patches
