# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rspec/core/rake_task'
require 'rubocop/rake_task'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new

task default: %i[spec rubocop]

desc 'Run all tests and linting'
task ci: %i[spec rubocop]

desc 'Install the gem locally'
task :install_local do
  sh 'gem build debug_ai.gemspec'
  sh 'gem install debug_ai-*.gem'
end

desc 'Release a new version'
task release: %i[spec rubocop] do
  Rake::Task['build'].invoke
  Rake::Task['release'].invoke
end
