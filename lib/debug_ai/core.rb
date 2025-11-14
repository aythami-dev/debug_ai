# frozen_string_literal: true

require 'net/http'
require 'json'
require 'uri'

module DebugAI
  module Core
    class << self
      def ask_ai(error_info)
        return nil unless DebugAI.configuration.valid?

        prompt = build_prompt(error_info)

        retries = 0
        begin
          response = make_api_request(prompt)
          parse_response(response)
        rescue StandardError => e
          retries += 1
          if retries <= DebugAI.configuration.max_retries
            sleep(retries * 0.5) # Progressive backoff
            retry
          else
            if DebugAI.configuration.verbose
              puts "DebugAI: Failed to get AI response after #{DebugAI.configuration.max_retries} retries: #{e.message}"
            end
            nil
          end
        end
      end

      private

      def build_prompt(context_or_error_info)
        # Handle new format (string from ContextBuilder) or old format (hash)
        if context_or_error_info.is_a?(String)
          # New format: already formatted by ContextBuilder
          enhance_context_for_stack_analysis(context_or_error_info)
        else
          # Old format: build prompt from hash (for backward compatibility)
          error_info = context_or_error_info
          context_str = if error_info[:context] && error_info[:context].is_a?(Hash)
                          error_info[:context].map { |k, v| "#{k}: #{v}" }.join(', ')
                        else
                          'None'
                        end
          backtrace_str = error_info[:backtrace]&.join("\n") || 'None'

          <<~PROMPT
            You are a Ruby debugging expert. Analyze this error and provide:
            1. A brief explanation of what caused the error
            2. Specific steps to fix it
            3. Best practices to prevent it in the future

            Error Details:
            - Class: #{error_info[:class]}
            - Message: #{error_info[:message]}
            - Context: #{context_str}

            Backtrace:
            #{backtrace_str}

            Please provide actionable debugging guidance.
          PROMPT
        end
      end

      # Enhance context to include stack trace analysis
      def enhance_context_for_stack_analysis(context)
        enhanced_prompt = context + "\n\n" + <<~STACK_ANALYSIS

          CRITICAL: Please analyze this error by examining EACH LEVEL of the execution path:

          🔍 STACK TRACE ANALYSIS REQUIRED:
          1. Start from the ROOT CAUSE (deepest in stack)
          2. Follow the execution flow UPWARD through each method call
          3. Explain HOW the error propagated through each layer
          4. Identify WHERE the problem actually originated
          5. Explain WHY this specific sequence led to the error

          For each level in the stack trace, provide:
          - What was this method trying to do?
          - What state/data was passed to it?
          - How did it contribute to the final error?
          - What was the execution context at this point?

          LEARNING OBJECTIVE: Understanding the complete error flow, not just the fix.
          Focus on the JOURNEY through the code that led to this failure.
        STACK_ANALYSIS

        enhanced_prompt
      end

      def make_api_request(prompt)
        uri = URI(DebugAI.configuration.api_url)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = (uri.scheme == 'https')
        http.read_timeout = DebugAI.configuration.timeout
        http.open_timeout = DebugAI.configuration.timeout

        request = Net::HTTP::Post.new(uri)
        request['Content-Type'] = 'application/json'

        # Add API key header if required
        request['Authorization'] = "Bearer #{DebugAI.configuration.api_key}" if DebugAI.configuration.api_key

        request.body = build_request_body(prompt).to_json

        response = http.request(request)

        raise "HTTP #{response.code}: #{response.message}" unless response.is_a?(Net::HTTPSuccess)

        response.body
      end

      def build_request_body(prompt)
        {
          model: DebugAI.configuration.model,
          messages: [
            {
              role: 'system',
              content: 'You are a helpful Ruby debugging assistant. Provide clear, concise, and actionable debugging advice.'
            },
            {
              role: 'user',
              content: prompt
            }
          ],
          max_tokens: 500,
          temperature: 0.3
        }
      end

      def parse_response(response_body)
        parsed = JSON.parse(response_body)

        # Handle different API response formats
        if parsed['choices'] && !parsed['choices'].empty?
          # OpenAI-style response
          parsed['choices'][0]['message']['content']
        elsif parsed['response']
          # Alternative response format
          parsed['response']
        elsif parsed['text']
          # Simple text response
          parsed['text']
        else
          puts "DebugAI: Unexpected response format: #{parsed}" if DebugAI.configuration.verbose
          'Unable to parse AI response'
        end
      rescue JSON::ParserError => e
        puts "DebugAI: Failed to parse JSON response: #{e.message}" if DebugAI.configuration.verbose
        'Failed to parse AI response'
      end
    end
  end
end
