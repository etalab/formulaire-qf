require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# TODO: remove when https://github.com/hotwired/turbo-rails/pull/601 gets released
require "action_cable/engine"
require "rails/test_unit/railtie"

# Before the config gem's hook: config/settings.yml reads the credentials
# before config/environments/test.rb loads. Without this, test falls back
# to config/credentials.yml.enc and whatever key the machine holds.
ActiveSupport.on_load(:before_configuration) do
  config.credentials.content_path = config.root.join("config/credentials/test.yml.enc") if Rails.env.test?
end

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module QuotientFamilial
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.1

    config.time_zone = "Europe/Paris"
    config.i18n.available_locales = [:fr]
    config.i18n.default_locale = :fr

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])
    config.active_job.queue_adapter = :good_job
    config.exceptions_app = ->(env) do
      request = ActionDispatch::Request.new(env)
      request.parameters
    rescue ActionController::BadRequest, ActionDispatch::Http::Parameters::ParseError
      ActionDispatch::PublicExceptions.new(Rails.public_path).call(env)
    else
      request.formats = [:json] if request.get_header("action_dispatch.original_path").start_with?("/api/")

      if request.format.json?
        ActionDispatch::PublicExceptions.new(Rails.public_path).call(env)
      else
        ErrorsController.action(:show).call(env)
      end
    end

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
