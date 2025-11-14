# frozen_string_literal: true

module DebugAI
  class Configuration
    attr_accessor :api_url, :api_key, :model, :timeout, :max_retries, :verbose,
                  :include_log_context, :include_code_context, :log_context_window,
                  :max_log_lines, :code_context_lines, :response_language,
                  :project_root, :max_files_context, :enable_file_analysis

    def initialize
      @api_url = ENV['DEBUG_AI_API_URL'] || 'http://localhost:1234/v1/chat/completions'
      @api_key = ENV['DEBUG_AI_API_KEY']
      @model = ENV['DEBUG_AI_MODEL'] || 'local-model'
      @timeout = (ENV['DEBUG_AI_TIMEOUT'] || '30').to_i
      @max_retries = (ENV['DEBUG_AI_MAX_RETRIES'] || '3').to_i
      @verbose = ENV['DEBUG_AI_VERBOSE'] == 'true'

      # Configuración de contexto de logs
      @include_log_context = ENV['DEBUG_AI_INCLUDE_LOG_CONTEXT'] != 'false'
      @log_context_window = (ENV['DEBUG_AI_LOG_CONTEXT_WINDOW'] || '10').to_i
      @max_log_lines = (ENV['DEBUG_AI_MAX_LOG_LINES'] || '200').to_i

      # Configuración de contexto de código
      @include_code_context = ENV['DEBUG_AI_INCLUDE_CODE_CONTEXT'] != 'false'
      @code_context_lines = (ENV['DEBUG_AI_CODE_CONTEXT_LINES'] || '15').to_i
      @max_files_context = (ENV['DEBUG_AI_MAX_FILES_CONTEXT'] || '5').to_i
      @enable_file_analysis = ENV['DEBUG_AI_ENABLE_FILE_ANALYSIS'] != 'false'

      # Configuración de idioma y proyecto
      @response_language = ENV['DEBUG_AI_RESPONSE_LANGUAGE'] || 'español'
      @project_root = ENV['DEBUG_AI_PROJECT_ROOT'] || detect_project_root
    end

    def api_key_required?
      !api_url.include?('localhost') && !api_url.include?('127.0.0.1')
    end

    def valid?
      return false if api_url.nil? || api_url.empty?
      return false if api_key_required? && (api_key.nil? || api_key.empty?)
      return false if model.nil? || model.empty?

      true
    end

    # Configuración para análisis avanzado
    def advanced_analysis_enabled?
      include_log_context || include_code_context
    end

    # Obtener instrucciones de idioma para la IA
    def language_instructions
      case response_language.downcase
      when 'español', 'spanish', 'es'
        spanish_instructions
      when 'english', 'inglés', 'en'
        english_instructions
      else
        spanish_instructions # Default a español
      end
    end

    private

    def detect_project_root
      current_dir = Dir.pwd

      # Buscar indicadores de proyecto
      indicators = %w[Gemfile package.json .git config/application.rb]

      indicators.each do |indicator|
        return current_dir if File.exist?(File.join(current_dir, indicator))
      end

      # Buscar en directorio padre
      parent_dir = File.dirname(current_dir)
      if parent_dir != current_dir && parent_dir != '/'
        indicators.each do |indicator|
          return parent_dir if File.exist?(File.join(parent_dir, indicator))
        end
      end

      current_dir
    end

    def spanish_instructions
      <<~INSTRUCTIONS
        INSTRUCCIONES IMPORTANTES - RESPONDE SIEMPRE EN ESPAÑOL:

        Eres un experto desarrollador de software especializado en debugging y análisis de código.
        Tu trabajo es analizar errores y proporcionar soluciones prácticas y sólidas.

        FORMATO DE RESPUESTA REQUERIDO:

        **ANÁLISIS DEL PROBLEMA:**
        - Identifica claramente cuál es el problema principal
        - Explica la causa raíz del error
        - Menciona el contexto y las circunstancias que llevaron al error

        **LOCALIZACIÓN EXACTA:**
        - Especifica el archivo y línea exacta donde ocurre el problema
        - Identifica métodos, clases o módulos involucrados
        - Señala variables o objetos que causan el error

        **SOLUCIÓN PROPUESTA:**
        - Proporciona una solución clara y específica
        - Incluye código corregido cuando sea necesario
        - Explica por qué esta solución funciona

        **PREVENCIÓN:**
        - Sugiere mejores prácticas para evitar errores similares
        - Propone validaciones o checks defensivos
        - Recomienda refactorizaciones si es necesario

        **IMPLEMENTACIÓN:**
        - Da pasos específicos para implementar la solución
        - Incluye cualquier dependencia o configuración necesaria
        - Menciona tests que deberían agregarse

        PRINCIPIOS IMPORTANTES:
        - Se específico y práctico en tus recomendaciones
        - Prioriza soluciones robustas y mantenibles
        - Considera el impacto en el resto del sistema
        - Usa ejemplos de código claros y comentados
        - Explica el "por qué" detrás de cada solución
      INSTRUCTIONS
    end

    def english_instructions
      <<~INSTRUCTIONS
        IMPORTANT INSTRUCTIONS - ALWAYS RESPOND IN ENGLISH:

        You are an expert software developer specialized in debugging and code analysis.
        Your job is to analyze errors and provide practical, solid solutions.

        REQUIRED RESPONSE FORMAT:

        🔍 **PROBLEM ANALYSIS:**
        - Clearly identify what the main problem is
        - Explain the root cause of the error
        - Mention context and circumstances that led to the error

        🎯 **EXACT LOCATION:**
        - Specify the exact file and line where the problem occurs
        - Identify methods, classes or modules involved
        - Point out variables or objects causing the error

        💡 **PROPOSED SOLUTION:**
        - Provide a clear and specific solution
        - Include corrected code when necessary
        - Explain why this solution works

        🛡️ **PREVENTION:**
        - Suggest best practices to avoid similar errors
        - Propose validations or defensive checks
        - Recommend refactoring if necessary

        🔧 **IMPLEMENTATION:**
        - Give specific steps to implement the solution
        - Include any necessary dependencies or configuration
        - Mention tests that should be added

        IMPORTANT PRINCIPLES:
        - Be specific and practical in your recommendations
        - Prioritize robust and maintainable solutions
        - Consider impact on the rest of the system
        - Use clear and commented code examples
        - Explain the "why" behind each solution
      INSTRUCTIONS
    end
  end
end
