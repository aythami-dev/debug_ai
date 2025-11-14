# frozen_string_literal: true

module DebugAI
  class LogParser
    attr_reader :log_path, :content

    def initialize(log_path = nil)
      @log_path = log_path
      @content = log_path ? read_log_file : nil
    end

    # Parse text directly instead of from file
    def parse_text(log_text)
      @content = log_text
      parse
    end

    # Parse the content into structured data
    def parse
      return { requests: [], queries: [] } unless @content

      # Simple parsing for Rails logs
      requests = extract_requests(@content)
      queries = extract_queries(@content)

      { requests: requests, queries: queries }
    end

    private

    def extract_requests(content)
      requests = []

      # Look for request start lines
      content.scan(/Started (\w+) "([^"]+)" for ([\d.]+) at (.+)/) do |method, path, ip, timestamp|
        request = {
          method: method,
          path: path,
          ip: ip,
          timestamp: timestamp
        }

        # Try to find controller and status for this request
        # This is a simplified approach
        if content =~ /Processing by ([^#]+)#(\w+)/
          request[:controller] = "#{::Regexp.last_match(1)}##{::Regexp.last_match(2)}"
        end

        request[:status] = ::Regexp.last_match(1).to_i if content =~ /Completed (\d+)/

        # Try to extract parameters
        if content =~ /Parameters: ({[^}]+})/
          begin
            require 'json'
            request[:parameters] = JSON.parse(::Regexp.last_match(1).gsub('=>', ':'))
          rescue JSON::ParserError
            # If JSON parsing fails, try a simple regex approach
            request[:parameters] = { 'id' => ::Regexp.last_match(1) } if ::Regexp.last_match(1) =~ /"id"=>"([^"]+)"/
          end
        end

        requests << request
      end

      requests
    end

    def extract_queries(content)
      queries = []

      # Look for SQL queries
      content.scan(/(\w+ Load) \(([^)]+)\)\s+(.+)/) do |operation, duration, sql|
        queries << {
          operation: operation,
          duration: duration,
          sql: sql.strip
        }
      end

      queries
    end

    # Read and parse the log file
    def read_log_file
      raise Error, "Log file not found: #{log_path}" unless File.exist?(log_path)

      File.read(log_path)
    rescue StandardError => e
      raise Error, "Error reading log file: #{e.message}"
    end

    # Parse log into individual entries
    def parse_entries
      entries = []
      current_entry = []

      content.each_line do |line|
        if rails_log_entry_start?(line)
          # Save previous entry if exists
          entries << current_entry.join if current_entry.any?
          # Start new entry
          current_entry = [line]
        else
          # Continue current entry
          current_entry << line
        end
      end

      # Add the last entry
      entries << current_entry.join if current_entry.any?

      entries
    end

    # Extract lines within a time range
    def extract_by_time_range(start_time, end_time)
      entries = parse_entries

      entries.select do |entry|
        timestamp = extract_timestamp(entry)
        next false unless timestamp

        timestamp >= start_time && timestamp <= end_time
      end
    end

    # Extract entries containing specific text
    def extract_by_pattern(pattern)
      entries = parse_entries

      entries.select do |entry|
        case pattern
        when String
          entry.include?(pattern)
        when Regexp
          entry.match?(pattern)
        else
          false
        end
      end
    end

    private

    # Check if line starts a new Rails log entry
    def rails_log_entry_start?(line)
      # Rails log entries typically start with timestamp and severity
      # Examples:
      # I, [2023-10-04T14:30:00.123456 #12345]  INFO -- : Started GET
      # D, [2023-10-04T14:30:00.123456 #12345] DEBUG -- : Processing by
      line.match?(/^[IDWEF], \[.*?\]\s+(INFO|DEBUG|WARN|ERROR|FATAL)/)
    end

    # Extract timestamp from log entry
    def extract_timestamp(entry)
      # Extract timestamp from Rails log format
      match = entry.match(/\[(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+)/)
      return nil unless match

      require 'time'
      Time.parse(match[1])
    rescue ArgumentError
      nil
    end
  end
end
