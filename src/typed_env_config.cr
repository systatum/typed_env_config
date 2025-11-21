require "yaml"

module TypedEnvConfig
  VERSION = "0.1.0"

  # when there's any error whatsoever on loading the config
  class LoadError < Exception
  end

  # when the key has never been assigned value
  class KeyError < Exception
  end

  @values = Hash(String, Nil | Bool | Float32 | Float64 | Int32 | Int64 | String).new
  @@default_values = {} of String => Nil | Bool | Float32 | Float64 | Int32 | Int64 | String
  @@env_keys = {} of String => String
  @@field_types = {} of String => String

  # define a field
  macro field(decl, default, envvar = nil)
    {% if decl.var.stringify.ends_with?("?") %}
      {% decl.raise "You cannot define a setting ending with '?' like `#{decl.var}'" %}
    {% end %}

    @@default_values[{{ decl.var.stringify }}] = {{ default }}

    {% if envvar %}
      @@env_keys[{{ decl.var.stringify }}] = {{ envvar }}
    {% else %}
      @@env_keys[{{ decl.var.stringify }}] = {{ decl.var.stringify.upcase }}
    {% end %}

    @@field_types[{{ decl.var.stringify }}] = {{ decl.type.stringify }}

    def {{ decl.var }}=(value : {{ decl.type }})
      key = {{ decl.var.stringify }}
      @values[key] = value
    end

    # test
    def {{ decl.var }} : {{ decl.type }}
      key = {{ decl.var.stringify }}

      if @values.has_key?(key)
        val = @values[key]

        if val.is_a?({{ decl.type }})
          return val
        end

        {% if decl.type.stringify == "Bool" %}
          val == "true" || val == "True" || val == "TRUE" ||
          val == "y" || val == "Y" || val == "yes" || val == "Yes" || val == "YES" ||
          val == "on" || val == "On" || val == "ON"
        {% elsif decl.type.stringify == "Int32" %}
          Int32.new(val.to_s)
        {% elsif decl.type.stringify == "Int64" %}
          Int64.new(val.to_s)
        {% elsif decl.type.stringify == "Float32" %}
          Float32.new(val.to_s)
        {% elsif decl.type.stringify == "Float64" %}
          Float64.new(val.to_s)
        {% else %}
          val.to_s
        {% end %}
      else
        @@default_values[key].as({{ decl.type }})
      end
    end
  end

  macro included
    # load a yaml file, if the file doesn't exist, we will raise an error;
    # if there's any error, we'll raise any error too!
    def self.load_from_yaml_file!(file : String, environment : String)
      config = self.new
      yml_path = File.expand_path(file)

      if File.exists?(yml_path)
        content = File.read(yml_path)
        parsed_content = YAML.parse(content)
        config.load_from_yaml(parsed_content, environment)
      else
        raise LoadError.new("Cannot load configuration file: #{file}; file doesn't exist")
      end

      return config
    rescue e : ::YAML::ParseException | ::KeyError
      raise LoadError.new(e.message)
    end
  end

  def load_from_yaml(yaml : YAML::Any, environment : String)
    assign_values_from_yaml(yaml[environment], "")
  end

  def load_from_env!
    @@env_keys.each do |field_name, env_var|
      if ENV.has_key?(env_var)
        assign_value_from_string(field_name, ENV[env_var], env_var)
      end
    end
  end

  def load_from_env : Bool
    begin
      load_from_env!
      true
    rescue
      false
    end
  end

  def load_from_env_file!(filename : String = ".env")
    path = File.expand_path(filename)
    unless File.exists?(path) || File.symlink?(path)
      raise LoadError.new("Environment file not found: #{filename}")
    end

    content = File.read(path)
    begin
      parsed = parse_env_string(content)
    rescue ex
      raise LoadError.new("Error parsing env file #{filename}: #{ex.message}")
    end

    @@env_keys.each do |field_name, env_var|
      if parsed.has_key?(env_var)
        assign_value_from_string(field_name, parsed[env_var], env_var)
      end
    end
    self
  end

  def load_from_env_file(filename : String = ".env") : Bool
    begin
      load_from_env_file!(filename)
      true
    rescue
      false
    end
  end

  def parse_env_string(env_vars : String) : Hash(String, String)
    hash = Hash(String, String).new

    env_vars.each_line do |line|
      line = line.chomp
      reader = Char::Reader.new(line)

      while reader.has_next? && reader.current_char.ascii_whitespace?
        reader.next_char
      end

      next if !reader.has_next? || reader.current_char == '#'

      key_builder = ""
      while reader.has_next?
        char = reader.current_char
        if char == '='
          reader.next_char
          break
        elsif char == '#'
          key_builder = ""
          break
        else
          key_builder += char.to_s
          reader.next_char
        end
      end

      next if key_builder.empty?
      key = key_builder.strip

      while reader.has_next? && reader.current_char.ascii_whitespace?
        reader.next_char
      end

      value_builder = ""
      in_double = false
      in_single = false
      while reader.has_next?
        char = reader.current_char

        if char == '"' && !in_single
          in_double = !in_double
          reader.next_char
          next
        elsif char == '\'' && !in_double
          in_single = !in_single
          reader.next_char
          next
        elsif char == '#' && !in_double && !in_single
          break
        else
          if char == '\\' && in_double
            reader.next_char
            if reader.has_next?
              esc = reader.current_char
              case esc
              when 'n'
                value_builder += "\n"
              when 'r'
                value_builder += "\r"
              when 't'
                value_builder += "\t"
              when '\\'
                value_builder += "\\"
              when '"'
                value_builder += "\""
              else
                value_builder += esc.to_s
              end
              reader.next_char
              next
            end
          end

          value_builder += char.to_s
          reader.next_char
        end
      end

      if in_double || in_single
        raise LoadError.new("Unterminated quoted value in line: #{line}")
      end

      value = value_builder.rstrip

      hash[key] = value
    end

    hash
  end

  private def assign_value_from_string(field_name : String, val : String, env_var : String? = nil)
    type = @@field_types[field_name]

    case type
    when "Int32"
      begin
        @values[field_name] = val.to_i32
      rescue
        raise LoadError.new("Environment variable #{env_var || field_name} has invalid value '#{val}' for type Int32")
      end
    when "Int64"
      begin
        @values[field_name] = val.to_i64
      rescue
        raise LoadError.new("Environment variable #{env_var || field_name} has invalid value '#{val}' for type Int64")
      end
    when "Float32"
      begin
        @values[field_name] = val.to_f32
      rescue
        raise LoadError.new("Environment variable #{env_var || field_name} has invalid value '#{val}' for type Float32")
      end
    when "Float64"
      begin
        @values[field_name] = val.to_f64
      rescue
        raise LoadError.new("Environment variable #{env_var || field_name} has invalid value '#{val}' for type Float64")
      end
    when "Bool"
      if ["0", "F", "false", "no", "NO", "", "FALSE"].includes?(val)
        @values[field_name] = false
      else
        @values[field_name] = true
      end
    when "String"
      @values[field_name] = val
    end
  end

  private def assign_values_from_yaml(yaml : YAML::Any, prefix = "")
    case raw = yaml.raw
    when Hash
      raw.each do |key, value|
        env_key = "#{prefix}_#{key.to_s}".lchop("_")
        assign_values_from_yaml(value, env_key)
      end
    else
      unless prefix.empty?
        value = raw.to_s
        variable_name = prefix

        @values[prefix] = value
      end
    end
  end
end
