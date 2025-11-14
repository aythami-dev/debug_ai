# frozen_string_literal: true

module DebugAI
  class LogContextExtractor
    attr_reader :log_file_paths, :parser

    def initialize(log_file_paths = [], parser: nil)
      @log_file_paths = Array(log_file_paths)
      @log_file_paths = detect_default_log_paths if @log_file_paths.empty?
      @parser = parser || LogParser.new
    end

    # Extrae contexto de logs alrededor de un error
    def extract_context_for_error(error_data, context_minutes = 5)
      context = {}

      @log_file_paths.each do |log_path|
        next unless File.exist?(log_path)

        log_context = extract_from_log_file(error_data, log_path, context_minutes)
        context[File.basename(log_path)] = log_context if log_context
      end

      context
    end

    # Obtiene datos parseados recientes (requests, queries, etc.)
    def extract_recent_parsed_data(minutes_back = 30)
      cutoff_time = Time.now - (minutes_back * 60)
      all_data = { requests: [], queries: [], errors: [] }

      @log_file_paths.each do |log_path|
        next unless File.exist?(log_path)

        recent_lines = extract_recent_log_lines(log_path, cutoff_time)
        next if recent_lines.empty?

        parsed_data = @parser.parse_text(recent_lines.join("\n"))

        # Combinar los datos parseados
        all_data[:requests].concat(parsed_data[:requests] || [])
        all_data[:queries].concat(parsed_data[:queries] || [])
        all_data[:errors].concat(parsed_data[:errors] || [])
      end

      all_data
    end

    # Encuentra requests relacionados con un error específico
    def find_related_requests(error_data, minutes_around = 10)
      error_time = parse_error_timestamp(error_data[:timestamp])
      return [] unless error_time

      window_start = error_time - (minutes_around * 60)
      window_end = error_time + (minutes_around * 60)

      related = []

      @log_file_paths.each do |log_path|
        next unless File.exist?(log_path)

        lines_in_window = extract_lines_in_time_window(log_path, window_start, window_end)
        parsed_data = @parser.parse_text(lines_in_window.join("\n"))

        if parsed_data[:requests]
          related.concat(
            parsed_data[:requests].select do |request|
              request_matches_error?(request, error_data)
            end
          )
        end
      end

      related.uniq { |r| "#{r[:method]}#{r[:path]}#{r[:timestamp]}" }
    end

    private

    def extract_from_log_file(error_data, log_path, context_minutes)
      error_time = parse_error_timestamp(error_data[:timestamp])
      return nil unless error_time

      # Obtener líneas alrededor del tiempo del error
      relevant_lines = extract_lines_around_time(log_path, error_time, context_minutes)
      return nil if relevant_lines.empty?

      # Parsear la sección relevante con tu parser existente
      parsed_context = @parser.parse_text(relevant_lines.join("\n"))

      {
        file_path: log_path,
        time_window: {
          start: error_time - (context_minutes * 60),
          end: error_time + (context_minutes * 60),
          error_time: error_time
        },
        raw_lines: relevant_lines.first(50), # Limitar para no sobrecargar
        parsed_data: parsed_context,
        related_requests: find_requests_for_error(parsed_context, error_data),
        related_queries: find_queries_for_error(parsed_context, error_data),
        performance_metrics: extract_performance_metrics(parsed_context)
      }
    end

    def extract_lines_around_time(log_path, target_time, window_minutes)
      window_start = target_time - (window_minutes * 60)
      window_end = target_time + (window_minutes * 60)

      relevant_lines = []

      File.foreach(log_path) do |line|
        timestamp = extract_timestamp_from_line(line)
        next unless timestamp

        if timestamp >= window_start && timestamp <= window_end
          relevant_lines << line
        elsif timestamp > window_end
          break # Asumir orden cronológico
        end
      end

      relevant_lines
    end

    def extract_lines_in_time_window(log_path, start_time, end_time)
      lines = []

      File.foreach(log_path) do |line|
        timestamp = extract_timestamp_from_line(line)
        next unless timestamp

        if timestamp >= start_time && timestamp <= end_time
          lines << line
        elsif timestamp > end_time
          break
        end
      end

      lines
    end

    def find_requests_for_error(parsed_data, error_data)
      return [] unless parsed_data[:requests]

      parsed_data[:requests].select do |request|
        request_matches_error?(request, error_data)
      end
    end

    def find_queries_for_error(parsed_data, error_data)
      return [] unless parsed_data[:queries]

      # Devolver todas las queries en la ventana de tiempo - pueden ser relevantes
      parsed_data[:queries]
    end

    def extract_performance_metrics(parsed_data)
      metrics = {}

      if parsed_data[:requests]
        statuses = parsed_data[:requests].map { |r| r[:status] }.compact
        metrics[:status_codes] = statuses.group_by(&:itself).transform_values(&:count)

        durations = parsed_data[:requests]
                      .map { |r| r[:duration] }
                      .compact
                      .map { |d| d.to_s.gsub(/ms$/, '').to_f }

        if durations.any?
          metrics[:avg_response_time] = "#{(durations.sum / durations.count).round(2)}ms"
          metrics[:max_response_time] = "#{durations.max}ms"
        end
      end

      if parsed_data[:queries]
        query_durations = parsed_data[:queries]
                           .map { |q| q[:duration] }
                           .compact
                           .map { |d| d.to_s.gsub(/ms$/, '').to_f }

        if query_durations.any?
          metrics[:avg_query_time] = "#{(query_durations.sum / query_durations.count).round(2)}ms"
          metrics[:total_queries] = query_durations.count
        end
      end

      metrics
    end

    def request_matches_error?(request, error_data)
      # Mismo controlador/acción
      return true if request[:controller] == error_data[:controller]

      # Error 500
      return true if request[:status] == 500

      # Misma ruta si está disponible
      if error_data[:path] && request[:path]
        return true if request[:path] == error_data[:path]
      end

      # Tiempo cercano al error
      if request[:timestamp] && error_data[:timestamp]
        return time_close_to_error?(request[:timestamp], error_data[:timestamp])
      end

      false
    end

    def time_close_to_error?(request_time, error_time, threshold_seconds = 120)
      begin
        req_time = Time.parse(request_time.to_s)
        err_time = parse_error_timestamp(error_time)
        return false unless err_time

        (req_time - err_time).abs <= threshold_seconds
      rescue ArgumentError
        false
      end
    end

    def parse_error_timestamp(timestamp)
      return timestamp if timestamp.is_a?(Time)
      return Time.parse(timestamp) if timestamp.is_a?(String)
      return Time.now # Fallback
    rescue ArgumentError
      Time.now
    end

    def extract_timestamp_from_line(line)
      # Formato Rails: "at 2024-01-15 10:30:00 +0000"
      if match = line.match(/at (\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} [+-]\d{4})/)
        Time.parse(match[1])
      # Formato ISO
      elsif match = line.match(/\[(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})/)
        Time.parse(match[1])
      # Formato syslog
      elsif match = line.match(/(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})/)
        Time.parse(match[1])
      end
    rescue ArgumentError
      nil
    end

    def extract_recent_log_lines(log_path, cutoff_time, max_lines = 2000)
      lines = File.readlines(log_path).last(max_lines)

      lines.select do |line|
        timestamp = extract_timestamp_from_line(line)
        timestamp && timestamp >= cutoff_time
      end
    end

    def detect_default_log_paths
      paths = []

      # Rails logs
      if defined?(Rails)
        rails_env = Rails.env rescue 'development'
        paths << Rails.root.join('log', "#{rails_env}.log").to_s
        paths << Rails.root.join('log', 'application.log').to_s
      end

      # Rutas comunes de logs
      common_paths = %w[
        log/production.log
        log/development.log
        log/application.log
        logs/app.log
        app.log
      ]

      common_paths.each do |path|
        paths << path if File.exist?(path)
      end

      paths.compact.uniq
    end
  end
end