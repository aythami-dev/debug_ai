# frozen_string_literal: true

require 'debug_ai'
require 'webmock/rspec'
require 'rspec'

# Configure WebMock to allow localhost connections for testing
WebMock.disable_net_connect!(allow_localhost: true)

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = '.rspec_status'

  # Disable RSpec exposing methods globally on Module and main
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  # Reset DebugAI configuration before each test
  config.before(:each) do
    DebugAI.configuration = nil
    DebugAI.configure do |debug_config|
      debug_config.api_url = 'http://localhost:3000/v1/chat/completions'
      debug_config.api_key = 'test_key'
      debug_config.model = 'test_model'
      debug_config.timeout = 5
      debug_config.max_retries = 1
      debug_config.verbose = false
    end
  end

  # Clean up WebMock stubs after each test
  config.after(:each) do
    WebMock.reset!
  end
end

# Helper method to stub AI API responses
def stub_ai_api(response_body = nil, status = 200)
  response_body ||= {
    choices: [
      {
        message: {
          content: 'This is a test AI response with debugging suggestions.'
        }
      }
    ]
  }.to_json

  stub_request(:post, 'http://localhost:3000/v1/chat/completions')
    .to_return(status: status, body: response_body, headers: { 'Content-Type' => 'application/json' })
end

# Helper method to create test errors
def create_test_error(message = 'Test error', klass = StandardError)
  raise klass, message
rescue StandardError => e
  e
end
