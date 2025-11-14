# frozen_string_literal: true

module DebugAI
  class ErrorExtractor
    attr_reader :parser

    def initialize(parser = nil)
      @parser = parser
    end

    # Extract errors from log data and text
    def extract_errors_from_log_data(log_data, log_text)
      errors = []

      # Split the text into lines and find errors
      lines = log_text.split("\n")
      current_error = nil

      lines.each do |line|
        # Look for error start pattern - match everything between first ( and last ):
        if line.match(/([A-Z][a-zA-Z:]*(?:Error|Exception|Violation)) \((.+)\):$/)
          # Save previous error if exists
          errors << current_error if current_error

          # Start new error
          current_error = {
            type: ::Regexp.last_match(1),
            message: ::Regexp.last_match(2),
            backtrace: [],
            request_context: log_data[:requests]&.first || {},
            sql_context: log_data[:queries]&.any? ? { queries: log_data[:queries] } : nil
          }
        elsif current_error && line.match(/^\s+(.+)/) && !line.strip.empty?
          # This is a backtrace line for the current error (starts with spaces and has content)
          current_error[:backtrace] << line.strip
        end
        # For empty lines or non-matching lines, we just continue
      end

      # Add the last error if exists
      errors << current_error if current_error

      errors.compact
    end

    # Parse error text directly (class method functionality as instance method)
    def parse_error_text(error_text)
      # Extract error type and message
      if error_text.match(/([A-Z][a-zA-Z:]*Error|[A-Z][a-zA-Z:]*Exception) \(([^)]+)\)/)
        error_type = ::Regexp.last_match(1)
        error_message = ::Regexp.last_match(2)
      else
        error_type = 'UnknownError'
        error_message = error_text.lines.first&.strip || 'Unknown error'
      end

      # Extract backtrace
      backtrace = error_text.split("\n")[1..-1] || []
      backtrace = backtrace.map(&:strip).reject(&:empty?)

      {
        type: error_type,
        message: error_message,
        backtrace: backtrace,
        request_context: {},
        sql_context: nil
      }
    end

    # Extract all errors from parsed log entries
    def extract_errors(options = {})
      entries = parser.parse_entries
      errors = []

      entries.each do |entry|
        next unless contains_error?(entry)

        error_data = parse_error_from_entry(entry)
        next unless error_data

        # Apply filters
        next if options[:error_class] && !error_data[:class].include?(options[:error_class])
        next if options[:since] && error_data[:timestamp] < options[:since]
        next if options[:until] && error_data[:timestamp] > options[:until]

        errors << error_data
      end

      # Sort by timestamp (newest first)
      errors.sort_by { |e| e[:timestamp] }.reverse
    end

    # Parse error from plain text
    def self.parse_error_text(error_text)
      lines = error_text.split("\n")

      error_line = lines.find { |line| line.match?(error_pattern) }
      return nil unless error_line

      match = error_line.match(error_pattern)
      return nil unless match

      {
        class: match[1],
        message: match[2],
        backtrace: extract_backtrace_from_text(lines),
        raw_text: error_text,
        timestamp: Time.now
      }
    end

    private

    # Check if log entry contains an error
    def contains_error?(entry)
      entry.match?(/(ERROR|FATAL)/) || entry.match?(error_pattern)
    end

    # Parse error details from log entry
    def parse_error_from_entry(entry)
      lines = entry.split("\n")

      # Find the main error line
      error_line = lines.find { |line| line.match?(error_pattern) }
      return nil unless error_line

      # Extract error class and message
      match = error_line.match(error_pattern)
      return nil unless match

      {
        class: match[1],
        message: match[2],
        backtrace: extract_backtrace_from_entry(entry),
        request_info: extract_request_info(entry),
        timestamp: extract_timestamp(entry),
        raw_entry: entry
      }
    end

    # Regular expression to match Ruby exceptions
    def self.error_pattern
      /([A-Z][a-zA-Z0-9_:]*(?:Error|Exception)): (.+)/
    end

    def error_pattern
      self.class.error_pattern
    end

    # Extract backtrace from log entry
    def extract_backtrace_from_entry(entry)
      lines = entry.split("\n")
      backtrace = []

      # Find backtrace lines (usually start with whitespace and file path)
      in_backtrace = false

      lines.each do |line|
        if line.match?(error_pattern)
          in_backtrace = true
          next
        end

        next unless in_backtrace

        # Rails backtrace lines typically look like:
        # "  app/controllers/users_controller.rb:15:in `show'"
        # "  /path/to/gem/file.rb:123:in `method_name'"
        if line.match?(/^\s+.*:\d+:in `.*'/) || line.match?(/^\s+.*:\d+/)
          backtrace << line.strip
        elsif backtrace.any?
          # End of backtrace
          break
        end
      end

      backtrace
    end

    # Extract backtrace from plain text
    def self.extract_backtrace_from_text(lines)
      backtrace = []
      in_backtrace = false

      lines.each do |line|
        if line.match?(error_pattern)
          in_backtrace = true
          next
        end

        next unless in_backtrace

        if line.match?(/^\s+.*:\d+:in `.*'/) || line.match?(/^\s+.*:\d+/)
          backtrace << line.strip
        elsif backtrace.any?
          break
        end
      end

      backtrace
    end

    # Extract request information from Rails log entry
    def extract_request_info(entry)
      info = {}

      # Extract HTTP method and path
      if match = entry.match(/Started (\w+) "([^"]+)" for/)
        info[:method] = match[1]
        info[:path] = match[2]
      end

      # Extract IP address
      if match = entry.match(/for ([\d.]+)/)
        info[:ip] = match[1]
      end

      # Extract processing info
      if match = entry.match(/Processing by ([^#]+)#(\w+)/)
        info[:controller] = match[1]
        info[:action] = match[2]
      end

      # Extract parameters
      if match = entry.match(/Parameters: ({.*})/)
        begin
          info[:parameters] = eval(match[1]) # Safe in this context
        rescue StandardError
          info[:parameters] = match[1]
        end
      end

      # Extract response status and time
      if match = entry.match(/Completed (\d+) .* in (\d+)ms/)
        info[:status] = match[1].to_i
        info[:duration] = match[2].to_i
      end

      info
    end

    # Extract timestamp from log entry
    def extract_timestamp(entry)
      match = entry.match(/\[(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+)/)
      return Time.now unless match

      require 'time'
      Time.parse(match[1])
    rescue ArgumentError
      Time.now
    end
  end
end
