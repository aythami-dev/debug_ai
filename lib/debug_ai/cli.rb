#!/usr/bin/env ruby
# frozen_string_literal: true

require 'optparse'

# Add the lib directory to the load path
$LOAD_PATH.unshift(File.expand_path('../lib', __dir__))

require 'debug_ai'

module DebugAI
  class CLI
    def self.start(args)
      new.start(args)
    end

    def start(args)
      command = args.first

      case command
      when 'analyze'
        analyze_command(args[1..])
      when 'search'
        search_command(args[1..])
      when 'config'
        config_command
      when 'version'
        version_command
      when '--help', '-h', nil
        help_command
      else
        puts "Unknown command: #{command}"
        help_command
        exit 1
      end
    end

    private

    def analyze_command(args)
      options = parse_analyze_options(args)

      if options[:log_file]
        analyze_log_file(options)
      elsif options[:live]
        analyze_live_input(options)
      else
        puts 'Error: Please specify a log file or use --live for stdin input'
        exit 1
      end
    end

    def search_command(args)
      options = parse_search_options(args)

      puts '🔍 Searching for errors...'
      # TODO: Implement search functionality
      puts 'Search feature coming soon!'
    end

    def config_command
      DebugAI.print_config
    end

    def version_command
      puts "DebugAI version #{DebugAI::VERSION}"
    end

    def help_command
      puts <<~HELP
        DebugAI - AI-powered log analysis for Ruby applications

        Usage: debug_ai <command> [options]

        Commands:
            analyze <file>      Analyze log file for errors
            analyze --live      Analyze errors from stdin (pipe logs)
            search              Search for specific errors in logs
            config              Show current configuration
            version             Show version
            help                Show this help

        Analyze Options:
            -f, --file FILE     Log file to analyze
            -l, --live          Read from stdin (for piping)
            -c, --count N       Number of recent errors to analyze (default: 10)
            -s, --since TIME    Analyze errors since timestamp (YYYY-MM-DD HH:MM)
            -u, --until TIME    Analyze errors until timestamp (YYYY-MM-DD HH:MM)
            -e, --error CLASS   Filter by error class (e.g., NoMethodError)
            --with-code         Include source code analysis from stacktraces
            --with-logs         Include log context around errors
            --language LANG     Response language: es (español) or en (english)
            -v, --verbose       Verbose output

        Examples:
            # Analyze Rails log file
            debug_ai analyze log/production.log

            # Analyze last 5 errors
            debug_ai analyze log/development.log --count 5

            # Advanced analysis with code and logs (recommended)
            debug_ai analyze log/production.log --with-code --with-logs --language es

            # Live analysis from tail
            tail -f log/production.log | debug_ai analyze --live

            # Filter by error type with code analysis
            debug_ai analyze log/production.log --error NoMethodError --with-code

            # Analyze errors in time range with full context
            debug_ai analyze log/production.log --since "2023-10-04 14:00" --with-logs

        Configuration:
            Set environment variables or use .env file:
            DEBUG_AI_API_URL=http://localhost:11434/v1/chat/completions
            DEBUG_AI_MODEL=codellama:7b-instruct
            DEBUG_AI_API_KEY=your_api_key (if needed)
            DEBUG_AI_VERBOSE=true

      HELP
    end

    def parse_analyze_options(args)
      options = {
        count: 10,
        verbose: false,
        with_code: false,
        with_logs: false,
        language: 'es'
      }

      OptionParser.new do |opts|
        opts.on('-f', '--file FILE', 'Log file to analyze') do |file|
          options[:log_file] = file
        end

        opts.on('-l', '--live', 'Read from stdin') do
          options[:live] = true
        end

        opts.on('-c', '--count N', Integer, 'Number of errors to analyze') do |count|
          options[:count] = count
        end

        opts.on('-s', '--since TIME', 'Analyze since timestamp') do |time|
          require 'time'
          options[:since] = Time.parse(time)
        rescue ArgumentError
          puts 'Invalid timestamp format. Use: YYYY-MM-DD HH:MM'
          exit 1
        end

        opts.on('-u', '--until TIME', 'Analyze until timestamp') do |time|
          require 'time'
          options[:until] = Time.parse(time)
        rescue ArgumentError
          puts 'Invalid timestamp format. Use: YYYY-MM-DD HH:MM'
          exit 1
        end

        opts.on('-e', '--error CLASS', 'Filter by error class') do |error_class|
          options[:error_class] = error_class
        end

        opts.on('--with-code', 'Include source code analysis from stacktraces') do
          options[:with_code] = true
        end

        opts.on('--with-logs', 'Include log context around errors') do
          options[:with_logs] = true
        end

        opts.on('--language LANG', 'Response language (es/en)') do |lang|
          if %w[es en spanish english español inglés].include?(lang.downcase)
            options[:language] = lang.downcase.start_with?('e') && !lang.downcase.start_with?('en') ? 'es' : lang.downcase.start_with?('en') ? 'en' : 'es'
          else
            puts 'Invalid language. Use: es (español) or en (english)'
            exit 1
          end
        end

        opts.on('-v', '--verbose', 'Verbose output') do
          options[:verbose] = true
        end
      end.parse!(args)

      # If no explicit file specified, check if first arg is a file
      if !options[:log_file] && !options[:live] && args.any?
        potential_file = args.first
        options[:log_file] = potential_file if File.exist?(potential_file)
      end

      options
    end

    def parse_search_options(args)
      options = {}

      OptionParser.new do |opts|
        opts.on('-p', '--pattern PATTERN', 'Search pattern') do |pattern|
          options[:pattern] = pattern
        end

        opts.on('-f', '--file FILE', 'Log file to search') do |file|
          options[:log_file] = file
        end
      end.parse!(args)

      options
    end

    def analyze_log_file(options)
      log_file = options[:log_file]

      unless File.exist?(log_file)
        puts "❌ Log file not found: #{log_file}"
        exit 1
      end

      # Configurar opciones avanzadas
      configure_advanced_options(options)

      puts "🔍 Analyzing log file: #{log_file}"
      puts "🤖 Using AI model: #{DebugAI.configuration.model}"
      puts "📝 Language: #{options[:language] == 'es' ? 'Español' : 'English'}"
      puts "🔧 Advanced features: Code(#{options[:with_code]}) Logs(#{options[:with_logs]})"
      puts '=' * 60

      begin
        results = DebugAI.analyze_log(log_file, options)

        # Handle string results (error messages)
        if results.is_a?(String)
          puts "❌ #{results}"
          return
        end

        if results.empty?
          puts '✅ No errors found in the log file.'
          return
        end

        puts "📊 Found #{results.length} error(s) to analyze:"
        puts

        results.first(options[:count]).each_with_index do |result, index|
          display_analysis_result(result, index + 1, options[:verbose])
        end
      rescue DebugAI::Error => e
        puts "❌ Error: #{e.message}"
        exit 1
      rescue StandardError => e
        puts "❌ Unexpected error: #{e.message}"
        puts e.backtrace if options[:verbose]
        exit 1
      end
    end

    def analyze_live_input(options)
      # Configurar opciones avanzadas
      configure_advanced_options(options)

      puts '🔍 Analyzing live input (Ctrl+C to stop)...'
      puts "🤖 Using AI model: #{DebugAI.configuration.model}"
      puts "📝 Language: #{options[:language] == 'es' ? 'Español' : 'English'}"
      puts "🔧 Advanced features: Code(#{options[:with_code]}) Logs(#{options[:with_logs]})"
      puts '=' * 60

      buffer = []

      begin
        $stdin.each_line do |line|
          buffer << line

          # Check if we have a complete error block
          next unless line.strip.empty? && buffer.any?

          text = buffer.join

          if contains_error?(text)
            puts "\n🚨 Error detected, analyzing..."
            result = DebugAI.analyze_error_text(text)
            display_analysis_result(result, nil, options[:verbose])
            puts "\n" + '=' * 60
          end

          buffer.clear
        end
      rescue Interrupt
        puts "\n👋 Analysis stopped."
      end
    end

    def contains_error?(text)
      text.match?(/([A-Z][a-zA-Z0-9_:]*(?:Error|Exception)): (.+)/)
    end

    def display_analysis_result(result, index, verbose)
      error = result[:error]
      analysis = result[:ai_analysis]

      if index
        puts "#{index}. #{error[:class]}: #{error[:message]}"
      else
        puts "#{error[:class]}: #{error[:message]}"
      end

      puts "   ⏰ #{error[:timestamp].strftime('%Y-%m-%d %H:%M:%S')}" if error[:timestamp]

      if error[:request_info] && error[:request_info][:method]
        req = error[:request_info]
        puts "   🌐 #{req[:method]} #{req[:path]}"
        puts "   🎯 #{req[:controller]}##{req[:action]}" if req[:controller]
      end

      if verbose && error[:backtrace] && error[:backtrace].any?
        puts '   📍 Primary location:'
        puts "      #{error[:backtrace].first}"
      end

      puts

      if analysis
        puts '🤖 AI Analysis:'
        puts '-' * 40
        puts analysis
      else
        puts '❌ Could not get AI analysis (check configuration)'
      end

      puts
    end

    def configure_advanced_options(options)
      # Configurar el análisis avanzado basado en opciones CLI
      DebugAI.configure do |config|
        # Habilitar análisis de código si se especifica
        config.include_code_context = options[:with_code]
        config.enable_file_analysis = options[:with_code]

        # Habilitar contexto de logs si se especifica
        config.include_log_context = options[:with_logs]

        # Configurar idioma
        config.response_language = options[:language]

        # Si se habilita análisis de código, detectar automáticamente el directorio del proyecto
        if options[:with_code]
          # Buscar directorio raíz del proyecto (donde hay Gemfile, package.json, etc.)
          current_dir = Dir.pwd
          while current_dir != '/' && !project_root?(current_dir)
            current_dir = File.dirname(current_dir)
          end

          if project_root?(current_dir)
            config.project_root = current_dir
            puts "🔍 Detected project root: #{current_dir}" if options[:verbose]
          else
            puts "⚠️  Warning: Could not detect project root. Code analysis may be limited."
            config.project_root = Dir.pwd
          end
        end
      end
    end

    def project_root?(path)
      %w[Gemfile package.json requirements.txt Cargo.toml go.mod].any? do |file|
        File.exist?(File.join(path, file))
      end
    end
  end
end

# Run CLI if called directly
DebugAI::CLI.start(ARGV) if __FILE__ == $0
