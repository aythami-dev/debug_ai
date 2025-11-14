# frozen_string_literal: true

# DebugAI Configuration
#
# This initializer configures DebugAI for your Rails application.
# You can also use environment variables in your .env file.

DebugAI.configure do |config|
  # API Configuration
  # config.api_url = ENV['DEBUG_AI_API_URL'] || 'http://localhost:1234/v1/chat/completions'
  # config.api_key = ENV['DEBUG_AI_API_KEY']
  # config.model = ENV['DEBUG_AI_MODEL'] || 'local-model'

  # Timeout and Retry Configuration
  # config.timeout = (ENV['DEBUG_AI_TIMEOUT'] || '30').to_i
  # config.max_retries = (ENV['DEBUG_AI_MAX_RETRIES'] || '3').to_i

  # General Configuration
  # config.verbose = ENV['DEBUG_AI_VERBOSE'] == 'true'
  # config.suppress_exceptions = ENV['DEBUG_AI_SUPPRESS_EXCEPTIONS'] == 'true'

  # Rails-specific Configuration
  # config.rails_environments = ENV['DEBUG_AI_RAILS_ENVIRONMENTS']&.split(',') || %w[development test]
end

# Uncomment to enable automatic error capture in Rails
# Rails.application.configure do
#   config.debug_ai.auto_capture = true
# end
