# frozen_string_literal: true

require_relative 'lib/debug_ai/version'

Gem::Specification.new do |spec|
  spec.name = 'debug_ai'
  spec.version = DebugAI::VERSION
  spec.authors = ['aythami.dev']
  spec.email = ['aythami.dev@gmail.com']

  spec.summary = 'AI-powered debugging assistant for Ruby applications'
  spec.description = 'AI-powered log and code analysis tool for Ruby/Rails applications with multilingual support'
  spec.homepage = 'https://github.com/YOUR_GITHUB_USERNAME/debug_ai'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 2.5.0'

  spec.metadata['allowed_push_host'] = 'https://rubygems.org'
  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = 'https://github.com/YOUR_GITHUB_USERNAME/debug_ai'
  spec.metadata['changelog_uri'] = 'https://github.com/YOUR_GITHUB_USERNAME/debug_ai/blob/main/CHANGELOG.md'

  # Specify which files should be added to the gem when it is released.
  spec.files = Dir[
    'lib/**/*',
    'exe/*',
    'generators/**/*',
    'README.md',
    'LICENSE.txt',
    'Rakefile',
    '.env.debug_ai.example'
  ].select { |f| File.file?(f) }
  spec.bindir = 'exe'
  spec.executables = ['debug_ai']
  spec.require_paths = ['lib']

  # Dependencies
  spec.add_dependency 'dotenv', '~> 2.8'
  spec.add_dependency 'json', '~> 2.0'
  if RUBY_VERSION >= '3.0.0'
    spec.add_dependency 'net-http', '~> 0.3'
  end

  # Development dependencies
  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rspec', '~> 3.13'
  spec.add_development_dependency 'rubocop', '~> 1.79'
  spec.add_development_dependency 'webmock', '~> 3.25'
end
