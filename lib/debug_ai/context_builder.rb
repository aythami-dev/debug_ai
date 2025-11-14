# frozen_string_literal: true

require_relative 'log_context_extractor'
require_relative 'code_context_extractor'

module DebugAI
  class ContextBuilder
    attr_reader :log_extractor, :code_extractor

    def initialize
      @log_extractor = LogContextExtractor.new if DebugAI.configuration.include_log_context
      @code_extractor = CodeContextExtractor.new(
        project_root: DebugAI.configuration.project_root
      ) if DebugAI.configuration.include_code_context
    end

    # Build context for multiple errors
    def build_context(errors)
      return "No hay errores para analizar" if errors.empty?

      if errors.length == 1
        build_single_error_context(errors.first)
      else
        build_multiple_errors_context(errors)
      end
    end

    # Format error data for AI consumption
    def format_for_ai(error_data)
      build_single_error_context(error_data)
    end

    private

    def build_single_error_context(error_data)
      context = []

      # Incluir instrucciones de idioma al principio
      context << DebugAI.configuration.language_instructions
      context << ""
      context << "🔍 SOLICITUD DE ANÁLISIS DE ERROR"
      context << "=" * 60
      context << ""

      # Detalles del error
      context << "💥 DETALLES DEL ERROR:"
      context << "Tipo: #{error_data[:type]}"
      context << "Mensaje: #{error_data[:message]}"
      context << ""

      # Contexto de request si está disponible
      if error_data[:request_context] && !error_data[:request_context].empty?
        req = error_data[:request_context]
        context << "🌐 CONTEXTO DE LA PETICIÓN:"
        context << "Método: #{req[:method]} #{req[:path]}" if req[:method] && req[:path]
        context << "Estado: #{req[:status]} Internal Server Error" if req[:status]
        context << "Timestamp: #{req[:timestamp]}" if req[:timestamp]
        context << "Parámetros: #{req[:parameters]}" if req[:parameters]
        context << ""
      end

      # Análisis de stack trace con código
      if error_data[:backtrace] && !error_data[:backtrace].empty?
        context << "📍 ANÁLISIS DEL STACK TRACE CON CÓDIGO:"
        context << ""

        context.concat(build_stacktrace_with_code(error_data[:backtrace]))
        context << ""
      end

      # Contexto de logs si está habilitado
      if @log_extractor && DebugAI.configuration.include_log_context
        log_context = extract_log_context(error_data)
        if log_context && !log_context.empty?
          context << "📋 CONTEXTO RELEVANTE DE LOGS:"
          context.concat(format_log_context(log_context))
          context << ""
        end
      end

      # Archivos relacionados si está habilitado
      if @code_extractor && DebugAI.configuration.include_code_context
        related_files = extract_related_files_context(error_data)
        if related_files && !related_files.empty?
          context << "📁 ARCHIVOS RELACIONADOS:"
          context.concat(format_related_files_context(related_files))
          context << ""
        end
      end

      # Contexto SQL si está disponible
      if error_data[:sql_context] && error_data[:sql_context][:queries]
        context << "💾 CONTEXTO DE BASE DE DATOS:"
        error_data[:sql_context][:queries].each do |query|
          context << "Query SQL: #{query[:sql]}" if query[:sql]
          context << "Duración: #{query[:duration]}" if query[:duration]
        end
        context << ""
      end

      # Prompt de análisis final
      context << "🤖 SOLICITUD DE ANÁLISIS COMPLETO:"
      context << "Con toda la información proporcionada (error, código, logs, contexto), proporciona:"
      context << ""
      context << "🔍 **ANÁLISIS DEL PROBLEMA:**"
      context << "- Identifica claramente cuál es el problema principal"
      context << "- Explica la causa raíz del error analizando el código"
      context << "- Menciona el contexto de logs que confirma el problema"
      context << ""
      context << "🎯 **LOCALIZACIÓN EXACTA:**"
      context << "- Archivo y línea exacta donde ocurre el problema"
      context << "- Variable o método específico que causa el error"
      context << "- Análisis del código en esa línea"
      context << ""
      context << "💡 **SOLUCIÓN PRÁCTICA:**"
      context << "- Código corregido específico"
      context << "- Explicación de por qué funciona la solución"
      context << "- Mejores prácticas para evitar errores similares"

      context.join("\n")
    end
      def build_multiple_errors_context(errors)
      context = []

      # Incluir instrucciones de idioma
      context << DebugAI.configuration.language_instructions
      context << ""
      context << "📊 MÚLTIPLES ERRORES DETECTADOS"
      context << "=" * 60
      context << ""
      context << "Estos errores ocurrieron en la misma petición y pueden estar relacionados:"
      context << ""

      errors.each_with_index do |error_data, index|
        context << "Error #{index + 1}: #{error_data[:type]}"
        context << "Mensaje: #{error_data[:message]}"

        # Agregar análisis de stack trace para cada error
        if error_data[:backtrace] && !error_data[:backtrace].empty?
          context << ""
          context << "📍 STACK TRACE:"
          error_data[:backtrace].first(3).each_with_index do |trace_line, trace_index|
            level = trace_index + 1
            context << "Nivel #{level}: #{trace_line}"
          end
        end

        context << ""
        context << "-" * 40
        context << ""
      end

      # Contexto de logs para múltiples errores
      if @log_extractor && DebugAI.configuration.include_log_context
        combined_log_context = extract_combined_log_context(errors)
        if combined_log_context && !combined_log_context.empty?
          context << "📋 CONTEXTO DE LOGS COMBINADO:"
          context.concat(format_log_context(combined_log_context))
          context << ""
        end
      end

      context << "🤖 SOLICITUD DE ANÁLISIS DE ERRORES MÚLTIPLES:"
      context << "Analiza estos errores relacionados y explica:"
      context << "1. Cómo están conectados estos errores"
      context << "2. El orden de ocurrencia de los errores"
      context << "3. Análisis de causa raíz para la cadena de errores"
      context << "4. Solución integral que aborde todos los errores"

      context.join("\n")
    end

    # Construir stack trace con código
    def build_stacktrace_with_code(backtrace_lines)
      context = []

      backtrace_lines.first(5).each_with_index do |trace_line, index|
        level = index + 1
        context << "Nivel #{level} #{level == 1 ? '(Punto de Entrada)' : level == 2 ? '(Propagación)' : '(Framework)'}:"
        context << "  #{trace_line}"

        # Extraer código si está habilitado
        if @code_extractor && level <= 3 # Solo los primeros 3 niveles
          file_context = extract_code_from_stacktrace_line(trace_line)
          if file_context
            context << ""
            context << "  📄 CÓDIGO EN #{file_context[:file_path]}:"
            if file_context[:error_line_content]
              context << "  → Línea #{file_context[:error_line_number]}: #{file_context[:error_line_content]}"
            end

            if file_context[:context_lines]
              context << "  📋 Contexto:"
              file_context[:context_lines].each do |line_info|
                marker = line_info[:is_error_line] ? "  ➤ " : "    "
                context << "#{marker}#{line_info[:line_number]}: #{line_info[:content]}"
              end
            end

            if file_context[:code_analysis]
              analysis = file_context[:code_analysis]
              if analysis[:variables_in_line]&.any?
                context << "  🔍 Variables en línea: #{analysis[:variables_in_line].join(', ')}"
              end
              if analysis[:method_calls]&.any?
                context << "  🔗 Llamadas a métodos: #{analysis[:method_calls].join(', ')}"
              end
            end
          end
        end

        context << ""
      end

      context
    end

    # Extraer contexto de logs
    def extract_log_context(error_data)
      return {} unless @log_extractor

      begin
        @log_extractor.extract_context_for_error(
          error_data,
          DebugAI.configuration.log_context_window
        )
      rescue => e
        puts "Advertencia: No se pudo extraer contexto de logs: #{e.message}" if DebugAI.configuration.verbose
        {}
      end
    end

    # Extraer contexto de logs combinado para múltiples errores
    def extract_combined_log_context(errors)
      return {} unless @log_extractor

      # Tomar el rango de tiempo más amplio
      earliest_time = errors.map { |e| e[:timestamp] }.compact.min
      latest_time = errors.map { |e| e[:timestamp] }.compact.max

      if earliest_time && latest_time
        window_minutes = ((latest_time - earliest_time) / 60).ceil + 5
        @log_extractor.extract_context_for_error(errors.first, window_minutes)
      else
        extract_log_context(errors.first)
      end
    end

    # Formatear contexto de logs
    def format_log_context(log_context)
      formatted = []

      log_context.each do |log_file, context_data|
        formatted << "📄 #{log_file}:"

        if context_data[:related_requests]&.any?
          formatted << "  🌐 Peticiones relacionadas:"
          context_data[:related_requests].first(3).each do |req|
            status_emoji = req[:status] == 500 ? "❌" : req[:status] == 200 ? "✅" : "⚠️"
            formatted << "    #{status_emoji} #{req[:method]} #{req[:path]} → #{req[:status]} (#{req[:timestamp]})"
          end
        end

        if context_data[:related_queries]&.any?
          formatted << "  💾 Consultas relacionadas:"
          context_data[:related_queries].first(3).each do |query|
            formatted << "    ⏱️ #{query[:duration]} - #{query[:sql]&.slice(0, 80)}..."
          end
        end

        if context_data[:performance_metrics]&.any?
          metrics = context_data[:performance_metrics]
          formatted << "  📊 Métricas de rendimiento:"
          formatted << "    • Tiempo promedio de respuesta: #{metrics[:avg_response_time]}" if metrics[:avg_response_time]
          formatted << "    • Tiempo máximo de respuesta: #{metrics[:max_response_time]}" if metrics[:max_response_time]
          formatted << "    • Total de consultas DB: #{metrics[:total_queries]}" if metrics[:total_queries]
        end

        formatted << ""
      end

      formatted
    end

    # Extraer contexto de archivos relacionados
    def extract_related_files_context(error_data)
      return {} unless @code_extractor

      # Obtener archivo principal del stack trace
      if error_data[:backtrace] && !error_data[:backtrace].empty?
        main_file = extract_main_file_from_stacktrace(error_data[:backtrace].first)
        return {} unless main_file

        @code_extractor.find_related_files(main_file)
      else
        {}
      end
    end

    # Formatear contexto de archivos relacionados
    def format_related_files_context(related_files)
      formatted = []

      related_files.each do |file_path, file_context|
        next unless file_context
        next if formatted.count >= DebugAI.configuration.max_files_context

        formatted << "📄 #{file_path}:"

        if file_context[:error]
          formatted << "  ❌ #{file_context[:error]}"
          next
        end

        formatted << "  📊 Tipo: #{file_context[:file_type]}, Líneas: #{file_context[:total_lines]}"

        if file_context[:file_summary]
          summary = file_context[:file_summary]

          if summary[:classes]&.any?
            formatted << "  🏗️ Clases: #{summary[:classes].map { |c| "#{c[:name]} (L#{c[:line]})" }.join(', ')}"
          end

          if summary[:methods]&.any?
            methods_list = summary[:methods].first(5).map { |m| "#{m[:name]} (L#{m[:line]})" }.join(', ')
            formatted << "  🔧 Métodos: #{methods_list}"
          end
        end

        formatted << ""
      end

      formatted
    end

    # Extraer código de una línea de stack trace
    def extract_code_from_stacktrace_line(trace_line)
      return nil unless @code_extractor

      # Parsear línea de stack trace: "app/controllers/users_controller.rb:12:in `show'"
      if match = trace_line.match(/^([^:]+):(\d+)(?::in\s+`([^']+)')?/)
        file_path = match[1]
        line_number = match[2].to_i
        method_name = match[3]

        @code_extractor.extract_file_context(file_path, line_number, method_name)
      end
    end

    # Extraer archivo principal de stack trace
    def extract_main_file_from_stacktrace(trace_line)
      if match = trace_line.match(/^([^:]+):/)
        match[1]
      end
    end
  end
end