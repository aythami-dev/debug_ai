# frozen_string_literal: true

require 'dotenv'
require_relative 'debug_ai/version'
require_relative 'debug_ai/configuration'
require_relative 'debug_ai/log_parser'
require_relative 'debug_ai/error_extractor'
require_relative 'debug_ai/log_context_extractor'
require_relative 'debug_ai/code_context_extractor'
require_relative 'debug_ai/context_builder'
require_relative 'debug_ai/core'
require_relative 'debug_ai/cli'

module DebugAI
  class Error < StandardError; end

  class << self
    attr_accessor :configuration

    def configure
      self.configuration ||= Configuration.new
      yield(configuration) if block_given?
    end

    # Analyze log file or log text for errors and get AI analysis
    def analyze_log(log_input, _options = {})
      # Validate configuration first
      return 'Error: Invalid configuration' unless configuration.valid?

      # Check if input is a file path or log text
      if File.exist?(log_input)
        # Input is a file path
        parser = LogParser.new(log_input)
        log_data = parser.parse
        errors = ErrorExtractor.new.extract_errors_from_log_data(log_data, parser.content)
      else
        # Input is log text directly
        parser = LogParser.new
        log_data = parser.parse_text(log_input)
        errors = ErrorExtractor.new.extract_errors_from_log_data(log_data, log_input)
      end

      return 'No errors found in the log' if errors.empty?

      # Build context and get AI analysis for each error
      errors.map do |error_data|
        context = ContextBuilder.new.build_context([error_data])
        ai_response = Core.ask_ai(context)

        {
          error: error_data,
          context: context,
          ai_analysis: ai_response
        }
      end
    rescue Error => e
      "Error: #{e.message}"
    rescue StandardError => e
      "Error: #{e.message}"
    end

    # Analyze specific error text
    def analyze_error_text(error_text, _options = {})
      return 'No error information provided' if error_text.nil? || error_text.strip.empty?

      begin
        # Parse the error text directly
        error_data = ErrorExtractor.new.parse_error_text(error_text)
        context = ContextBuilder.new.build_context([error_data])
        ai_response = Core.ask_ai(context)

        return ai_response if ai_response

        'Failed to get AI analysis'
      rescue StandardError => e
        "Failed to get AI analysis: #{e.message}"
      end
    end

    # Print current configuration
    def print_config
      puts "\n🔧 DebugAI Configuration:"
      puts '-' * 40
      puts "API URL: #{configuration.api_url}"
      puts "Model: #{configuration.model}"
      puts "API Key: #{'*' * (configuration.api_key&.length || 0)}" if configuration.api_key
      puts "Timeout: #{configuration.timeout}s"
      puts "Max Retries: #{configuration.max_retries}"
      puts "Verbose: #{configuration.verbose}"
      puts "Configuration Valid: #{configuration.valid? ? '✅' : '❌'}"
      puts '-' * 40 + "\n"
    end
  end

  # Initialize configuration
  configure
end

# Load environment variables if .env exists
Dotenv.load if File.exist?('.env')
