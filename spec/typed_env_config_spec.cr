require "./spec_helper"

class AppSettings
  include TypedEnvConfig

  field small_number : Int32, default: 0
  field big_number : Int64, default: 0
  field small_decimal : Float32, default: 0.0
  field big_decimal : Float64, default: 0.0
  field outwardly_inherited : Bool, default: false
  field ligo_app_cors_whitelist : String, default: ""
  field ligo_undefined_key : String, default: "undefined"
end

class CustomEnvSettings
  include TypedEnvConfig

  field custom_var : String, default: "default", envvar: "MY_CUSTOM_VAR"
  field custom_number : Int32, default: 0, envvar: "MY_CUSTOM_NUMBER"
  field custom_bool : Bool, default: false, envvar: "MY_CUSTOM_BOOL"
end

describe TypedEnvConfig do
  context "when loading undefined environment" do
    it "raises a LoadError" do
      expect_raises(TypedEnvConfig::LoadError) do
        AppSettings.load_from_yaml_file!("spec/fixtures/app_settings.yml", "undefined")
      end
    end
  end

  context "fetching set variables" do
    it "parses String value correctly as per environment" do
      dev_config = AppSettings.load_from_yaml_file!("spec/fixtures/app_settings.yml", "development")
      prod_config = AppSettings.load_from_yaml_file!("spec/fixtures/app_settings.yml", "production")

      dev_config.ligo_app_cors_whitelist.should eq("*")
      prod_config.ligo_app_cors_whitelist.should eq("https://systatum.com")
    end

    it "parses Boolean value correctly as per environment" do
      truthy_values = ["true", "\"true\"", "True", "TRUE", "y", "Y", "yes", "Yes", "YES", "on", "On", "ON"]

      truthy_values.each do |truthy_value|
        yaml_content = <<-YAML
          development:
            outwardly_inherited: false
          production:
            outwardly_inherited: #{truthy_value}
        YAML
        parsed_content = YAML.parse(yaml_content)

        dev_config = AppSettings.new
        dev_config.load_from_yaml(parsed_content, "development")
        prod_config = AppSettings.new
        prod_config.load_from_yaml(parsed_content, "production")

        dev_config.outwardly_inherited.should eq(false)
        prod_config.outwardly_inherited.should eq(true)
      end
    end

    it "parses Int32 values correctly as per environment" do
      yaml_content = <<-YAML
        development:
          small_number: 2147483647
        production:
          small_number: -2147483648
      YAML
      parsed_content = YAML.parse(yaml_content)

      dev_config = AppSettings.new
      dev_config.load_from_yaml(parsed_content, "development")
      prod_config = AppSettings.new
      prod_config.load_from_yaml(parsed_content, "production")

      dev_config.small_number.should eq(2147483647)
      prod_config.small_number.should eq(-2147483648)
    end

    it "parses Int64 values correctly as per environment" do
      yaml_content = <<-YAML
        development:
          big_number: 9223372036854775807
        production:
          big_number: -9223372036854775808
      YAML
      parsed_content = YAML.parse(yaml_content)

      dev_config = AppSettings.new
      dev_config.load_from_yaml(parsed_content, "development")
      prod_config = AppSettings.new
      prod_config.load_from_yaml(parsed_content, "production")

      dev_config.big_number.should eq(9223372036854775807)
      prod_config.big_number.should eq(-9223372036854775808)
    end

    it "parses Float32 values correctly as per environment" do
      yaml_content = <<-YAML
        development:
          small_decimal: 3.402823466385288598117041e+38
        production:
          small_decimal: -3.402823466385288598117041e+38
      YAML
      parsed_content = YAML.parse(yaml_content)

      dev_config = AppSettings.new
      dev_config.load_from_yaml(parsed_content, "development")
      prod_config = AppSettings.new
      prod_config.load_from_yaml(parsed_content, "production")

      dev_config.small_decimal.should eq(3.402823466385288598117041e+38)
      prod_config.small_decimal.should eq(-3.402823466385288598117041e+38)
    end

    it "parses Float64 values correctly as per environment" do
      yaml_content = <<-YAML
        development:
          big_decimal: 1.797693134862315708145274237317043567981e+308
        production:
          big_decimal: -1.797693134862315708145274237317043567981e+308
      YAML
      parsed_content = YAML.parse(yaml_content)

      dev_config = AppSettings.new
      dev_config.load_from_yaml(parsed_content, "development")
      prod_config = AppSettings.new
      prod_config.load_from_yaml(parsed_content, "production")

      dev_config.big_decimal.should eq(1.797693134862315708145274237317043567981e+308)
      prod_config.big_decimal.should eq(-1.797693134862315708145274237317043567981e+308)
    end
  end

  context "when fetching unset variables" do
    it "returns default value" do
      dev_config = AppSettings.load_from_yaml_file!("spec/fixtures/app_settings.yml", "development")
      prod_config = AppSettings.load_from_yaml_file!("spec/fixtures/app_settings.yml", "production")

      dev_config.ligo_undefined_key.should eq("undefined")
      prod_config.ligo_undefined_key.should eq("undefined")
    end
  end

  context "when loading from environment variables" do
    it "loads string from default env var" do
      ENV["LIGO_APP_CORS_WHITELIST"] = "from_env"
      config = AppSettings.new
      config.load_from_env!
      config.ligo_app_cors_whitelist.should eq("from_env")
      ENV.delete("LIGO_APP_CORS_WHITELIST")
    end

    it "loads int32 from default env var" do
      ENV["SMALL_NUMBER"] = "12345"
      config = AppSettings.new
      config.load_from_env!
      config.small_number.should eq(12345)
      ENV.delete("SMALL_NUMBER")
    end

    it "loads int64 from default env var" do
      ENV["BIG_NUMBER"] = "9223372036854775807"
      config = AppSettings.new
      config.load_from_env!
      config.big_number.should eq(9223372036854775807_i64)
      ENV.delete("BIG_NUMBER")
    end

    it "loads float32 from default env var" do
      ENV["SMALL_DECIMAL"] = "3.14"
      config = AppSettings.new
      config.load_from_env!
      config.small_decimal.should eq(3.14_f32)
      ENV.delete("SMALL_DECIMAL")
    end

    it "loads float64 from default env var" do
      ENV["BIG_DECIMAL"] = "3.141592653589793"
      config = AppSettings.new
      config.load_from_env!
      config.big_decimal.should eq(3.141592653589793)
      ENV.delete("BIG_DECIMAL")
    end

    it "loads bool from default env var (true cases)" do
      ["true", "1", "yes", "foo"].each do |val|
        ENV["OUTWARDLY_INHERITED"] = val
        config = AppSettings.new
        config.load_from_env!
        config.outwardly_inherited.should eq(true)
      end
      ENV.delete("OUTWARDLY_INHERITED")
    end

    it "loads bool from default env var (false cases)" do
      ["0", "F", "false", "no", "NO", "", "FALSE"].each do |val|
        ENV["OUTWARDLY_INHERITED"] = val
        config = AppSettings.new
        config.load_from_env!
        config.outwardly_inherited.should eq(false)
      end
      ENV.delete("OUTWARDLY_INHERITED")
    end

    it "raises error on invalid int32" do
      ENV["SMALL_NUMBER"] = "invalid"
      config = AppSettings.new
      expect_raises(TypedEnvConfig::LoadError, "Environment variable SMALL_NUMBER has invalid value 'invalid' for type Int32") do
        config.load_from_env!
      end
      ENV.delete("SMALL_NUMBER")
    end

    it "raises error on invalid int64" do
      ENV["BIG_NUMBER"] = "invalid"
      config = AppSettings.new
      expect_raises(TypedEnvConfig::LoadError, "Environment variable BIG_NUMBER has invalid value 'invalid' for type Int64") do
        config.load_from_env!
      end
      ENV.delete("BIG_NUMBER")
    end

    it "raises error on invalid float32" do
      ENV["SMALL_DECIMAL"] = "invalid"
      config = AppSettings.new
      expect_raises(TypedEnvConfig::LoadError, "Environment variable SMALL_DECIMAL has invalid value 'invalid' for type Float32") do
        config.load_from_env!
      end
      ENV.delete("SMALL_DECIMAL")
    end

    it "raises error on invalid float64" do
      ENV["BIG_DECIMAL"] = "invalid"
      config = AppSettings.new
      expect_raises(TypedEnvConfig::LoadError, "Environment variable BIG_DECIMAL has invalid value 'invalid' for type Float64") do
        config.load_from_env!
      end
      ENV.delete("BIG_DECIMAL")
    end

    it "works after loading from YAML file" do
      ENV["LIGO_APP_CORS_WHITELIST"] = "overridden_from_env"
      config = AppSettings.load_from_yaml_file!("spec/fixtures/app_settings.yml", "development")

      config.ligo_app_cors_whitelist.should eq("*")

      config.load_from_env!
      config.ligo_app_cors_whitelist.should eq("overridden_from_env")

      ENV.delete("LIGO_APP_CORS_WHITELIST")
    end

    it "doesn't change values when env var is not set" do
      config = AppSettings.new

      config.ligo_app_cors_whitelist = "initial_value"
      config.small_number = 42

      config.load_from_env!

      config.ligo_app_cors_whitelist.should eq("initial_value")
      config.small_number.should eq(42)
    end
  end

  context "with custom environment variable name" do
    it "loads from custom env var" do
      ENV["MY_CUSTOM_VAR"] = "custom_value"
      config = CustomEnvSettings.new
      config.load_from_env!
      config.custom_var.should eq("custom_value")
      ENV.delete("MY_CUSTOM_VAR")
    end

    it "loads different types from custom env vars" do
      ENV["MY_CUSTOM_VAR"] = "custom_string"
      ENV["MY_CUSTOM_NUMBER"] = "999"
      ENV["MY_CUSTOM_BOOL"] = "true"

      config = CustomEnvSettings.new
      config.load_from_env!

      config.custom_var.should eq("custom_string")
      config.custom_number.should eq(999)
      config.custom_bool.should eq(true)

      ENV.delete("MY_CUSTOM_VAR")
      ENV.delete("MY_CUSTOM_NUMBER")
      ENV.delete("MY_CUSTOM_BOOL")
    end

    it "uses default values when custom env vars are not set" do
      config = CustomEnvSettings.new
      config.load_from_env!

      config.custom_var.should eq("default")
      config.custom_number.should eq(0)
      config.custom_bool.should eq(false)
    end
  end

  context "with dotenv integration" do
    it "loads values from .env_example file" do
      TypedEnvConfig.load_env_file("spec/fixtures/.env_example")

      config = AppSettings.new

      config.ligo_app_cors_whitelist.should eq("")
      config.small_number.should eq(0)
      config.outwardly_inherited.should eq(false)
      config.ligo_undefined_key.should eq("undefined")

      config.load_from_env!

      config.ligo_app_cors_whitelist.should eq("loaded_from_dotenv")
      config.small_number.should eq(9000)
      config.outwardly_inherited.should eq(true)
      config.ligo_undefined_key.should eq("defined_in_env")
    end

    it "does not override existing ENV variables by default" do
      ENV["LIGO_APP_CORS_WHITELIST"] = "system_value"

      TypedEnvConfig.load_env_file("spec/fixtures/.env_example")

      config = AppSettings.new
      config.load_from_env!

      config.ligo_app_cors_whitelist.should eq("system_value")

      ENV.delete("LIGO_APP_CORS_WHITELIST")
    end

    it "overrides existing ENV variables when override flag is true" do
      ENV["LIGO_APP_CORS_WHITELIST"] = "system_value"

      TypedEnvConfig.load_env_file("spec/fixtures/.env_example", true)

      config = AppSettings.new
      config.load_from_env!

      config.ligo_app_cors_whitelist.should eq("loaded_from_dotenv")

      ENV.delete("LIGO_APP_CORS_WHITELIST")
    end
  end
end
