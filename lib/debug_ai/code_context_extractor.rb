# frozen_string_literal: true

module DebugAI
  class CodeContextExtractor
    attr_reader :project_root, :max_lines_per_file, :context_lines

    def initialize(project_root: nil, max_lines_per_file: 100, context_lines: 10)
      @project_root = project_root || detect_project_root
      @max_lines_per_file = max_lines_per_file
      @context_lines = context_lines
    end

    # Extrae código relevante basado en un stack trace
    def extract_code_context_from_stacktrace(stacktrace_lines)
      code_context = {}

      stacktrace_lines.each do |line|
        file_info = parse_stacktrace_line(line)
        next unless file_info

        file_context = extract_file_context(
          file_info[:file],
          file_info[:line_number],
          file_info[:method]
        )

        if file_context
          code_context[file_info[:file]] = file_context
        end
      end

      code_context
    end

    # Extrae contexto de un archivo específico en una línea específica
    def extract_file_context(file_path, error_line_number = nil, method_name = nil)
      full_path = resolve_file_path(file_path)

      unless full_path && File.exist?(full_path)
        return {
          file_path: file_path,
          exists: false,
          error: "No se pudo leer el archivo: #{file_path}"
        }
      end

      begin
        lines = File.readlines(full_path)
        return nil if lines.empty?

        context = {
          file_path: file_path,
          full_path: full_path,
          total_lines: lines.count,
          file_type: detect_file_type(full_path),
          last_modified: File.mtime(full_path)
        }

        if error_line_number
          context.merge!(extract_line_context(lines, error_line_number, method_name))
        else
          context.merge!(extract_full_file_summary(lines, full_path))
        end

        context
      rescue => e
        {
          file_path: file_path,
          error: "No se pudo leer el archivo: #{e.message}",
          exists: File.exist?(full_path)
        }
      end
    end

    # Busca archivos relacionados (controladores, modelos, vistas, etc.)
    def find_related_files(primary_file_path)
      related = {}
      base_name = File.basename(primary_file_path, '.*')

      # Para controladores de Rails, buscar modelo y vistas
      if primary_file_path.include?('controllers')
        related.merge!(find_rails_related_files(primary_file_path))
      end

      # Buscar archivos con nombres similares
      related.merge!(find_similar_named_files(base_name))

      # Buscar archivos que importan/requieren este archivo
      related.merge!(find_files_that_reference(primary_file_path))

      related
    end

    # Analiza dependencias y imports
    def analyze_file_dependencies(file_path)
      full_path = resolve_file_path(file_path)
      return {} unless full_path && File.exist?(full_path)

      dependencies = {
        requires: [],
        includes: [],
        extends: [],
        imports: []
      }

      File.foreach(full_path) do |line|
        # Ruby requires y require_relative
        if match = line.match(/require(?:_relative)?\s+['"]([^'"]+)['"]/)
          dependencies[:requires] << match[1]
        end

        # Ruby includes/extends
        if match = line.match(/(include|extend)\s+([A-Z][A-Za-z0-9_:]+)/)
          key = "#{match[1]}s".to_sym  # Convertir 'include' a 'includes', 'extend' a 'extends'
          dependencies[key] << match[2]
        end

        # JavaScript/TypeScript imports
        if match = line.match(/import\s+.*?\s+from\s+['"]([^'"]+)['"]/)
          dependencies[:imports] << match[1]
        end
      end

      dependencies
    end

    private

    def parse_stacktrace_line(line)
      # Formato Rails: "app/controllers/users_controller.rb:12:in `show'"
      if match = line.match(/^([^:]+):(\d+)(?::in\s+`([^']+)')?/)
        {
          file: match[1],
          line_number: match[2].to_i,
          method: match[3]
        }
      # Formato alternativo: "app/controllers/users_controller.rb:12"
      elsif match = line.match(/^([^:]+):(\d+)/)
        {
          file: match[1],
          line_number: match[2].to_i,
          method: nil
        }
      end
    end

    def resolve_file_path(file_path)
      # Si es ruta absoluta, usar tal como está
      return file_path if file_path.start_with?('/')

      # Si es relativa, resolver desde el directorio del proyecto
      File.join(@project_root, file_path)
    end

    def detect_project_root
      current_dir = Dir.pwd

      # Buscar indicadores de proyecto Rails
      rails_indicators = %w[Gemfile config/application.rb app/controllers]

      rails_indicators.each do |indicator|
        if File.exist?(File.join(current_dir, indicator))
          return current_dir
        end
      end

      # Buscar en directorios padre
      parent_dir = File.dirname(current_dir)
      if parent_dir != current_dir && parent_dir != '/'
        rails_indicators.each do |indicator|
          if File.exist?(File.join(parent_dir, indicator))
            return parent_dir
          end
        end
      end

      current_dir
    end

    def detect_file_type(file_path)
      extension = File.extname(file_path).downcase

      case extension
      when '.rb' then 'Ruby'
      when '.js' then 'JavaScript'
      when '.ts' then 'TypeScript'
      when '.erb' then 'ERB Template'
      when '.html' then 'HTML'
      when '.css', '.scss', '.sass' then 'Stylesheet'
      when '.yml', '.yaml' then 'YAML'
      when '.json' then 'JSON'
      else 'Unknown'
      end
    end

    def extract_line_context(lines, error_line_number, method_name = nil)
      start_line = [1, error_line_number - @context_lines].max
      end_line = [lines.count, error_line_number + @context_lines].min

      context_lines_content = lines[(start_line - 1)...end_line].map.with_index(start_line) do |line, line_num|
        {
          line_number: line_num,
          content: line.rstrip,
          is_error_line: line_num == error_line_number
        }
      end

      context = {
        error_line_number: error_line_number,
        context_start: start_line,
        context_end: end_line,
        context_lines: context_lines_content,
        error_line_content: lines[error_line_number - 1]&.rstrip
      }

      # Si tenemos el nombre del método, intentar encontrar su definición
      if method_name
        method_context = find_method_definition(lines, method_name, error_line_number)
        context[:method_context] = method_context if method_context
      end

      # Analizar el contexto del error
      context[:code_analysis] = analyze_error_context(lines, error_line_number)

      context
    end

    def extract_full_file_summary(lines, file_path)
      # Siempre extraer la estructura del archivo
      base_summary = {
        file_summary: extract_file_structure(lines, file_path)
      }

      # Para archivos pequeños, incluir todo el contenido también
      if lines.count <= @max_lines_per_file
        base_summary.merge!({
          full_content: lines.map.with_index(1) do |line, line_num|
            { line_number: line_num, content: line.rstrip }
          end
        })
      else
        # Para archivos grandes, incluir solo head y tail
        base_summary.merge!({
          head_lines: lines.first(20).map.with_index(1) do |line, line_num|
            { line_number: line_num, content: line.rstrip }
          end,
          tail_lines: lines.last(10).map.with_index(lines.count - 9) do |line, line_num|
            { line_number: line_num, content: line.rstrip }
          end
        })
      end

      base_summary
    end

    def extract_file_structure(lines, file_path)
      structure = {
        classes: [],
        modules: [],
        methods: [],
        important_lines: []
      }

      lines.each_with_index do |line, index|
        line_num = index + 1
        stripped = line.strip

        # Clases
        if match = stripped.match(/^class\s+([A-Z][A-Za-z0-9_]*)/i)
          structure[:classes] << { name: match[1], line: line_num }
        end

        # Módulos
        if match = stripped.match(/^module\s+([A-Z][A-Za-z0-9_]*)/i)
          structure[:modules] << { name: match[1], line: line_num }
        end

        # Métodos
        if match = stripped.match(/^def\s+([a-z_][a-z0-9_]*[!?]?)/i)
          structure[:methods] << { name: match[1], line: line_num }
        end

        # Líneas importantes (comentarios TODO, FIXME, etc.)
        if stripped.match(/(TODO|FIXME|BUG|HACK|NOTE):/i)
          structure[:important_lines] << { content: stripped, line: line_num }
        end
      end

      structure
    end

    def find_method_definition(lines, method_name, around_line)
      # Buscar la definición del método hacia atrás desde la línea de error
      start_search = [1, around_line - 50].max

      (start_search...around_line).reverse_each do |line_num|
        line = lines[line_num - 1]
        if line&.match(/^\s*def\s+#{Regexp.escape(method_name)}\b/)
          # Encontrar el final del método
          method_end = find_method_end(lines, line_num)

          return {
            definition_line: line_num,
            end_line: method_end,
            full_method: lines[(line_num - 1)...method_end].map(&:rstrip)
          }
        end
      end

      nil
    end

    def find_method_end(lines, start_line)
      depth = 0

      (start_line...lines.count).each do |line_num|
        line = lines[line_num - 1].strip

        depth += 1 if line.match(/\b(def|class|module|if|unless|case|while|for|begin)\b/)
        depth -= 1 if line.match(/\bend\b/)

        return line_num if depth == 0 && line == 'end'
      end

      lines.count
    end

    def analyze_error_context(lines, error_line_number)
      error_line = lines[error_line_number - 1]
      return {} unless error_line

      analysis = {}

      # Detectar variables involucradas
      variables = error_line.scan(/[a-z_][a-z0-9_]*/).uniq
      analysis[:variables_in_line] = variables

      # Detectar llamadas a métodos
      method_calls = error_line.scan(/\.([a-z_][a-z0-9_]*[!?]?)/).flatten
      analysis[:method_calls] = method_calls

      # Detectar if/else/case context
      if error_line.match?(/\b(if|unless|case|when)\s/)
        analysis[:conditional_context] = true
      end

      # Buscar variables nil cercanas
      nearby_nil_checks = []
      context_start = [1, error_line_number - 5].max
      context_end = [lines.count, error_line_number + 5].min

      (context_start...context_end).each do |line_num|
        line = lines[line_num - 1]
        if line&.match?(/\.nil\?|== nil|!= nil/)
          nearby_nil_checks << line_num
        end
      end

      analysis[:nearby_nil_checks] = nearby_nil_checks if nearby_nil_checks.any?

      analysis
    end

    def find_rails_related_files(controller_path)
      related = {}

      # Extraer nombre del controlador
      controller_name = File.basename(controller_path, '.rb')
      # Implementación simple de singularize para evitar dependencia de Rails
      model_name = controller_name.gsub(/_controller$/, '').gsub(/s$/, '')

      # Buscar modelo
      model_path = "app/models/#{model_name}.rb"
      if File.exist?(File.join(@project_root, model_path))
        related[:model] = extract_file_context(model_path)
      end

      # Buscar vistas
      views_dir = "app/views/#{controller_name.gsub(/_controller$/, '')}"
      full_views_dir = File.join(@project_root, views_dir)

      if Dir.exist?(full_views_dir)
        related[:views] = {}
        Dir.glob("#{full_views_dir}/*.erb").each do |view_file|
          view_name = File.basename(view_file, '.erb')
          related[:views][view_name] = extract_file_context(
            File.join(views_dir, File.basename(view_file))
          )
        end
      end

      related
    end

    def find_similar_named_files(base_name)
      related = {}

      # Buscar archivos con nombres similares en directorios comunes
      search_patterns = [
        "**/*#{base_name}*",
        "**/#{base_name}_*",
        "**/*_#{base_name}.*"
      ]

      search_patterns.each do |pattern|
        Dir.glob(File.join(@project_root, pattern)).each do |file_path|
          next unless File.file?(file_path)

          relative_path = file_path.sub(@project_root + '/', '')
          if related.count < 5
            related[relative_path] = extract_file_context(relative_path)
          end
        end
      end

      related
    end

    def find_files_that_reference(target_file)
      related = {}
      target_basename = File.basename(target_file, '.*')

      # Buscar archivos que requieran o referencien el archivo objetivo
      Dir.glob(File.join(@project_root, "**/*.rb")).each do |file_path|
        next if file_path.include?(target_file)

        begin
          file_content = File.read(file_path)
          if file_content.match?(/require.*#{Regexp.escape(target_basename)}|#{Regexp.escape(target_basename)}/)
            relative_path = file_path.sub(@project_root + '/', '')
            if related.count < 3
              related[relative_path] = extract_file_context(relative_path)
            end
          end
        rescue => e
          # Ignorar archivos que no se pueden leer
          next
        end
      end

      related
    end
  end
end